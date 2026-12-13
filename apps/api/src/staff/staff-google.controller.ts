import { Controller, Get, Header, Inject, Req, Res } from "@nestjs/common";
import type { NodeRequest, NodeResponse } from "@nestjs/platform-node";
import { ApiQuery, ApiTags } from "@nestjs/swagger";
import {
  API_ROUTES,
  opaqueTokenSchema,
  staffGoogleCallbackQuerySchema,
  staffSessionSchema,
} from "@tallylane/contracts";
import { createRemoteJWKSet, jwtVerify } from "jose";
import { createHash } from "node:crypto";
import passport from "passport";
import { Strategy as GoogleStrategy, type Profile } from "passport-google-oauth20";
import { z } from "zod";
import {
  API_CLOCK,
  API_CONFIGURATION,
  type ApiClock,
  type ApiConfiguration,
} from "../configuration.js";
import { Database } from "../database.js";
import { ApiError } from "../http/api-error.filter.js";
import { ApiFailures, ApiResult } from "../http/openapi-response.js";
import { Anonymous } from "../identity/access.guard.js";
import { credentialHash, newCredential } from "../identity/credentials.js";
import { StaffSessions } from "./staff-sessions.js";

const cookieName = "tallylane_staff_oauth";
class GoogleCodeStrategy extends GoogleStrategy {
  override tokenParams(options: { verifier?: string }) {
    return { code_verifier: options.verifier };
  }
}

@Controller()
@ApiTags("Staff")
export class StaffGoogleController {
  private readonly auth = new passport.Authenticator();
  private readonly keys: ReturnType<typeof createRemoteJWKSet>;

  constructor(
    private readonly database: Database,
    private readonly sessions: StaffSessions,
    @Inject(API_CONFIGURATION) private readonly config: ApiConfiguration,
    @Inject(API_CLOCK) private readonly clock: ApiClock,
  ) {
    const {
      STAFF_GOOGLE_CLIENT_ID: clientID,
      STAFF_GOOGLE_CLIENT_SECRET: clientSecret,
      STAFF_GOOGLE_CALLBACK_URL: callbackURL,
    } = config;
    const testOrigin = config.STAFF_GOOGLE_TEST_ORIGIN;
    this.keys = createRemoteJWKSet(
      new URL(
        testOrigin ? new URL("/keys", testOrigin) : "https://www.googleapis.com/oauth2/v3/certs",
      ),
      { timeoutDuration: 2_000 },
    );
    if (!clientID || !clientSecret || !callbackURL) return;
    this.auth.use(
      new GoogleCodeStrategy(
        {
          clientID,
          clientSecret,
          callbackURL,
          skipUserProfile: true,
          ...(testOrigin && { tokenURL: new URL("/token", testOrigin).href }),
        },
        (
          _access: string,
          _refresh: string,
          parameters: { id_token?: unknown },
          _profile: Profile,
          done: (error: unknown, user?: object) => void,
        ) => done(null, parameters),
      ),
    );
  }

  @Anonymous()
  @Get(API_ROUTES.staffGoogleStart)
  @ApiResult(302, "Redirect to Google with a browser-bound staff challenge", undefined, true)
  @ApiFailures(429, 503)
  async start(@Res() response: NodeResponse) {
    const { clientId, callback } = this.settings();
    const verifier = newCredential();
    const challenge = await this.database.staffChallenge.create({
      data: {
        nonce: await credentialHash(verifier),
        expiresAt: new Date(this.clock().getTime() + 300_000),
      },
    });
    const redirect = new URL("https://accounts.google.com/o/oauth2/v2/auth");
    redirect.search = new URLSearchParams({
      client_id: clientId,
      redirect_uri: callback.href,
      response_type: "code",
      scope: "openid",
      state: challenge.id,
      nonce: challenge.id,
      code_challenge_method: "S256",
      code_challenge: createHash("sha256").update(verifier).digest("base64url"),
      prompt: "select_account",
    }).toString();
    this.setHeaders(response, callback, verifier, 300);
    response.redirect(302, redirect.href);
  }

  @Anonymous()
  @Get(API_ROUTES.staffGoogleCallback)
  @Header("Cache-Control", "no-store")
  @ApiQuery({ name: "state", required: true, description: "One-use OAuth browser state" })
  @ApiQuery({ name: "code", required: true, description: "Authorization code supplied by Google" })
  @ApiResult(200, "Revocable staff session issued to a granted identity", staffSessionSchema, true)
  @ApiFailures(401, 429, 503)
  async finish(@Req() request: NodeRequest, @Res({ passthrough: true }) response: NodeResponse) {
    const { clientId, callback } = this.settings();
    this.setHeaders(response, callback, "", 0);
    const query = staffGoogleCallbackQuerySchema.safeParse(request.query);
    const cookies = request.headers.cookie?.split(";").map((part) => part.trim()) ?? [];
    const matches = cookies.filter((part) => part.startsWith(`${cookieName}=`));
    const verifier = opaqueTokenSchema.safeParse(
      matches.length === 1 && matches[0].slice(cookieName.length + 1),
    );
    if (!query.success || !verifier.success) throw new ApiError("UNAUTHORIZED");

    const now = this.clock();
    const claim = await this.database.staffChallenge.updateMany({
      where: {
        id: query.data.state,
        nonce: await credentialHash(verifier.data),
        expiresAt: { gt: now },
        consumedAt: null,
      },
      data: { consumedAt: now },
    });
    if (claim.count !== 1) throw new ApiError("UNAUTHORIZED");
    const passportRequest = Object.assign(Object.create(null), { query: query.data });
    const token = await new Promise<string>((resolve, reject) => {
      const options = { session: false, verifier: verifier.data };
      const authenticate = this.auth.authenticate(
        "google",
        options,
        (error: unknown, result: unknown) => {
          const parsed = z.object({ id_token: z.string().min(1).max(12_000) }).safeParse(result);
          if (error || !parsed.success) reject(new ApiError("UNAUTHORIZED"));
          else resolve(parsed.data.id_token);
        },
      );
      authenticate(
        passportRequest as Parameters<typeof authenticate>[0],
        response as unknown as Parameters<typeof authenticate>[1],
        () => reject(new ApiError("UNAUTHORIZED")),
      );
    });
    let subject: string;
    try {
      const { payload } = await jwtVerify(token, this.keys, {
        algorithms: ["RS256"],
        issuer: ["https://accounts.google.com", "accounts.google.com"],
        audience: clientId,
        requiredClaims: ["iat", "exp", "sub", "nonce"],
        maxTokenAge: "5m",
        currentDate: this.clock(),
      });
      if (
        !payload.sub ||
        payload.sub.length > 255 ||
        payload.nonce !== query.data.state ||
        payload.aud !== clientId ||
        (payload.azp !== undefined && payload.azp !== clientId)
      ) {
        throw new ApiError("UNAUTHORIZED");
      }
      subject = payload.sub;
    } catch {
      throw new ApiError("UNAUTHORIZED");
    }
    return this.sessions.issue(`google:${await credentialHash(subject)}`);
  }

  private settings() {
    const { STAFF_GOOGLE_CLIENT_ID: clientId, STAFF_GOOGLE_CALLBACK_URL: callback } = this.config;
    if (!clientId || !callback) throw new ApiError("UNAVAILABLE");
    return { clientId, callback: new URL(callback) };
  }

  private setHeaders(response: NodeResponse, callback: URL, value: string, maxAge: number) {
    const secure = callback.protocol === "https:" ? "; Secure" : "";
    response.setHeader("Cache-Control", "no-store");
    response.setHeader("Referrer-Policy", "no-referrer");
    response.setHeader(
      "Set-Cookie",
      `${cookieName}=${value}; Path=${API_ROUTES.staffGoogleCallback}; HttpOnly; SameSite=Lax; Max-Age=${maxAge}${secure}`,
    );
  }
}
