import { createHash } from "node:crypto";
import type { ConnectorAuthorization, ConnectorId } from "@tallylane/contracts";
import { z } from "zod";
import type { ApiConfiguration } from "../configuration.js";
import { ApiError } from "../http/api-error.filter.js";
import { newCredential } from "../identity/credentials.js";
import {
  googleConnectorScopeUrls,
  isGoogleConnectorId,
  type GoogleConnectorId,
} from "./connector-catalog.js";
import {
  EncryptedConnectorTokenStore,
  type Context7ConnectorCredential,
  type GoogleConnectorCredential,
} from "./connector-token-store.js";

export type ConnectorFetcher = (
  input: string | URL | Request,
  init?: RequestInit,
) => Promise<Response>;

export type CompletedConnectorAuthorization = {
  accountId: string;
  id: ConnectorId;
};

/** Completes a link only after the server has authorized the provider. */
export interface ConnectorAuthorizer {
  configured(id: ConnectorId): boolean;
  authorize(accountId: string, id: ConnectorId): Promise<void>;
  revoke?(accountId: string, id: ConnectorId): Promise<void>;
  /** Drops the stored credential even when the provider cannot be told to revoke it. */
  forget?(accountId: string, id: ConnectorId): Promise<void>;
  hasCredential?(accountId: string, id: ConnectorId): boolean;
  beginAuthorization?(accountId: string, id: ConnectorId): Promise<ConnectorAuthorization>;
  completeAuthorization?(
    state: string,
    code: string,
    scope: string | undefined,
  ): Promise<CompletedConnectorAuthorization>;
  accessToken?(accountId: string, id: ConnectorId): Promise<string>;
}

/** Default authorizer: no provider credentials are configured, so linking stays unavailable. */
export class UnavailableConnectorAuthorizer implements ConnectorAuthorizer {
  configured(): boolean {
    return false;
  }

  authorize(): Promise<void> {
    return Promise.reject(new ApiError("UNAVAILABLE"));
  }
}

type PendingGoogleAuthorization = {
  accountId: string;
  connectorId: GoogleConnectorId;
  verifier: string;
  expiresAt: number;
};

export type GoogleConnectorAuthorizerOptions = {
  clientId: string;
  clientSecret: string;
  callbackUrl: string;
  tokenStore: EncryptedConnectorTokenStore;
  clock?: () => Date;
  fetcher?: ConnectorFetcher;
  authEndpoint?: string;
  tokenEndpoint?: string;
  revokeEndpoint?: string;
};

const googleTokenResponseSchema = z.object({
  access_token: z.string().min(1).max(4096),
  expires_in: z.number().int().positive().max(31_536_000),
  refresh_token: z.string().min(1).max(4096).optional(),
  scope: z.string().min(1).max(1024).optional(),
  token_type: z.literal("Bearer"),
});

const googleRefreshResponseSchema = z.object({
  access_token: z.string().min(1).max(4096),
  expires_in: z.number().int().positive().max(31_536_000),
  refresh_token: z.string().min(1).max(4096).optional(),
  scope: z.string().min(1).max(1024).optional(),
  token_type: z.literal("Bearer"),
});

export class GoogleConnectorAuthorizer implements ConnectorAuthorizer {
  private readonly tokenStore: EncryptedConnectorTokenStore;
  private readonly clock: () => Date;
  private readonly fetcher: ConnectorFetcher;
  private readonly authEndpoint: string;
  private readonly tokenEndpoint: string;
  private readonly revokeEndpoint: string;
  private readonly pending = new Map<string, PendingGoogleAuthorization>();

  constructor(private readonly options: GoogleConnectorAuthorizerOptions) {
    this.tokenStore = options.tokenStore;
    this.clock = options.clock ?? (() => new Date());
    this.fetcher = options.fetcher ?? fetch;
    this.authEndpoint = options.authEndpoint ?? "https://accounts.google.com/o/oauth2/v2/auth";
    this.tokenEndpoint = options.tokenEndpoint ?? "https://oauth2.googleapis.com/token";
    this.revokeEndpoint = options.revokeEndpoint ?? "https://oauth2.googleapis.com/revoke";
  }

  configured(id: ConnectorId): boolean {
    return isGoogleConnectorId(id);
  }

  authorize(): Promise<void> {
    // Google linking requires the browser authorization redirect and callback.
    return Promise.reject(new ApiError("UNAVAILABLE"));
  }

  async beginAuthorization(accountId: string, id: ConnectorId): Promise<ConnectorAuthorization> {
    if (!isGoogleConnectorId(id)) throw new ApiError("UNAVAILABLE");
    const now = this.clock();
    this.prunePending(now.getTime());
    const state = newCredential();
    const verifier = newCredential();
    const expiresAt = new Date(now.getTime() + 600_000);
    this.pending.set(this.stateKey(state), {
      accountId,
      connectorId: id,
      verifier,
      expiresAt: expiresAt.getTime(),
    });
    const url = new URL(this.authEndpoint);
    url.search = new URLSearchParams({
      client_id: this.options.clientId,
      redirect_uri: this.options.callbackUrl,
      response_type: "code",
      scope: googleConnectorScopeUrls[id],
      access_type: "offline",
      prompt: "consent",
      state,
      code_challenge_method: "S256",
      code_challenge: this.pkceChallenge(verifier),
    }).toString();
    return { authorizationUrl: url.href, expiresAt: expiresAt.toISOString() };
  }

  async completeAuthorization(
    state: string,
    code: string,
    scope: string | undefined,
  ): Promise<CompletedConnectorAuthorization> {
    const key = this.stateKey(state);
    const pending = this.pending.get(key);
    this.pending.delete(key);
    if (!pending || pending.expiresAt <= this.clock().getTime()) {
      throw new ApiError("UNAUTHORIZED");
    }
    const expectedScope = googleConnectorScopeUrls[pending.connectorId];
    if (scope !== undefined) {
      const requested = this.scopes(scope);
      if (requested.length !== 1 || requested[0] !== expectedScope) {
        throw new ApiError("UNAVAILABLE");
      }
    }
    const response = await this.request(this.tokenEndpoint, {
      method: "POST",
      headers: {
        "Content-Type": "application/x-www-form-urlencoded",
        Accept: "application/json",
      },
      body: new URLSearchParams({
        grant_type: "authorization_code",
        code,
        client_id: this.options.clientId,
        client_secret: this.options.clientSecret,
        redirect_uri: this.options.callbackUrl,
        code_verifier: pending.verifier,
      }).toString(),
    });
    if (!response.ok) throw new ApiError("UNAVAILABLE");
    const payload = await this.json(response);
    const parsed = googleTokenResponseSchema.safeParse(payload);
    if (!parsed.success) throw new ApiError("UNAVAILABLE");
    const token = parsed.data;
    const granted = this.scopes(token.scope ?? "");
    if (!this.allowsOnly(granted, expectedScope)) {
      await this.revokeToken(token.refresh_token ?? token.access_token).catch(() => {});
      throw new ApiError("UNAVAILABLE");
    }
    if (!token.refresh_token) {
      await this.revokeToken(token.access_token).catch(() => {});
      throw new ApiError("UNAVAILABLE");
    }
    const credential: GoogleConnectorCredential = {
      provider: "google",
      accessToken: token.access_token,
      refreshToken: token.refresh_token,
      scopes: granted,
      expiresAt: new Date(this.clock().getTime() + token.expires_in * 1000).toISOString(),
      tokenType: "Bearer",
    };
    this.tokenStore.set(pending.accountId, pending.connectorId, credential);
    return { accountId: pending.accountId, id: pending.connectorId };
  }

  hasCredential(accountId: string, id: ConnectorId): boolean {
    return isGoogleConnectorId(id) && this.tokenStore.has(accountId, id);
  }

  async accessToken(accountId: string, id: ConnectorId): Promise<string> {
    if (!isGoogleConnectorId(id)) throw new ApiError("UNAVAILABLE");
    const credential = this.tokenStore.get(accountId, id);
    if (!credential || credential.provider !== "google") {
      throw new ApiError("UNAVAILABLE");
    }
    const now = this.clock();
    if (new Date(credential.expiresAt).getTime() > now.getTime() + 60_000) {
      return credential.accessToken;
    }
    const expectedScope = googleConnectorScopeUrls[id];
    const response = await this.request(this.tokenEndpoint, {
      method: "POST",
      headers: {
        "Content-Type": "application/x-www-form-urlencoded",
        Accept: "application/json",
      },
      body: new URLSearchParams({
        grant_type: "refresh_token",
        refresh_token: credential.refreshToken,
        client_id: this.options.clientId,
        client_secret: this.options.clientSecret,
      }).toString(),
    });
    if (!response.ok) throw new ApiError("UNAVAILABLE");
    const parsed = googleRefreshResponseSchema.safeParse(await this.json(response));
    if (!parsed.success) throw new ApiError("UNAVAILABLE");
    const token = parsed.data;
    const granted = token.scope === undefined ? credential.scopes : this.scopes(token.scope);
    if (!this.allowsOnly(granted, expectedScope)) throw new ApiError("UNAVAILABLE");
    const refreshed: GoogleConnectorCredential = {
      provider: "google",
      accessToken: token.access_token,
      refreshToken: token.refresh_token ?? credential.refreshToken,
      scopes: granted,
      expiresAt: new Date(now.getTime() + token.expires_in * 1000).toISOString(),
      tokenType: "Bearer",
    };
    this.tokenStore.set(accountId, id, refreshed);
    return refreshed.accessToken;
  }

  async revoke(accountId: string, id: ConnectorId): Promise<void> {
    if (!isGoogleConnectorId(id)) return;
    const credential = this.tokenStore.get(accountId, id);
    if (!credential) return;
    if (credential.provider !== "google") throw new ApiError("UNAVAILABLE");
    await this.revokeToken(credential.refreshToken ?? credential.accessToken);
    this.tokenStore.delete(accountId, id);
  }

  async forget(accountId: string, id: ConnectorId): Promise<void> {
    await this.revoke(accountId, id).catch(() => {});
    if (isGoogleConnectorId(id)) this.tokenStore.delete(accountId, id);
  }

  private async revokeToken(token: string) {
    const response = await this.request(this.revokeEndpoint, {
      method: "POST",
      headers: {
        "Content-Type": "application/x-www-form-urlencoded",
        Accept: "application/json",
      },
      body: new URLSearchParams({ token }).toString(),
    });
    if (response.status === 400) return;
    if (!response.ok) throw new ApiError("UNAVAILABLE");
  }

  private async request(input: string, init: RequestInit) {
    try {
      return await this.fetcher(input, {
        ...init,
        signal: AbortSignal.timeout(15_000),
      });
    } catch {
      throw new ApiError("UNAVAILABLE");
    }
  }

  private async json(response: Response): Promise<unknown> {
    try {
      return await response.json();
    } catch {
      throw new ApiError("UNAVAILABLE");
    }
  }

  private scopes(value: string) {
    return value.split(/\s+/).filter(Boolean);
  }

  private allowsOnly(granted: readonly string[], expected: string) {
    return granted.length === 1 && granted[0] === expected;
  }

  private stateKey(state: string) {
    return createHash("sha256").update(state).digest("hex");
  }

  private pkceChallenge(verifier: string) {
    return createHash("sha256").update(verifier).digest("base64url");
  }

  private prunePending(now: number) {
    for (const [key, pending] of this.pending) {
      if (pending.expiresAt <= now) this.pending.delete(key);
    }
  }
}

export type Context7ConnectorAuthorizerOptions = {
  apiKey: string;
  tokenStore: EncryptedConnectorTokenStore;
  fetcher?: ConnectorFetcher;
  apiOrigin?: string;
};

export class Context7ConnectorAuthorizer implements ConnectorAuthorizer {
  private readonly tokenStore: EncryptedConnectorTokenStore;
  private readonly fetcher: ConnectorFetcher;
  private readonly apiOrigin: string;

  constructor(private readonly options: Context7ConnectorAuthorizerOptions) {
    this.tokenStore = options.tokenStore;
    this.fetcher = options.fetcher ?? fetch;
    this.apiOrigin = options.apiOrigin ?? "https://context7.com";
  }

  configured(id: ConnectorId): boolean {
    return id === "context7";
  }

  async authorize(accountId: string, id: ConnectorId): Promise<void> {
    if (id !== "context7") throw new ApiError("UNAVAILABLE");
    const url = new URL("/api/v2/libs/search", this.apiOrigin);
    url.searchParams.set("libraryName", "next.js");
    url.searchParams.set("query", "setup");
    let response: Response;
    try {
      response = await this.fetcher(url.href, {
        method: "GET",
        headers: {
          Authorization: `Bearer ${this.options.apiKey}`,
          Accept: "application/json",
        },
        signal: AbortSignal.timeout(15_000),
      });
    } catch {
      throw new ApiError("UNAVAILABLE");
    }
    if (!response.ok) throw new ApiError("UNAVAILABLE");
    let payload: unknown;
    try {
      payload = await response.json();
    } catch {
      throw new ApiError("UNAVAILABLE");
    }
    const parsed = z.object({ results: z.array(z.unknown()).min(1) }).safeParse(payload);
    if (!parsed.success) throw new ApiError("UNAVAILABLE");
    const credential: Context7ConnectorCredential = {
      provider: "context7",
      apiKey: this.options.apiKey,
      scopes: ["docs.read"],
    };
    this.tokenStore.set(accountId, id, credential);
  }

  async revoke(accountId: string, id: ConnectorId): Promise<void> {
    if (id === "context7") this.tokenStore.delete(accountId, id);
  }

  hasCredential(accountId: string, id: ConnectorId): boolean {
    return id === "context7" && this.tokenStore.has(accountId, id);
  }

  async accessToken(accountId: string, id: ConnectorId): Promise<string> {
    if (id !== "context7") throw new ApiError("UNAVAILABLE");
    const credential = this.tokenStore.get(accountId, id);
    if (!credential || credential.provider !== "context7") {
      throw new ApiError("UNAVAILABLE");
    }
    return credential.apiKey;
  }
}

export class ConfiguredConnectorAuthorizer implements ConnectorAuthorizer {
  private readonly delegates: Map<ConnectorId, ConnectorAuthorizer>;

  constructor(
    delegates: Map<ConnectorId, ConnectorAuthorizer>,
    private readonly tokenStore?: EncryptedConnectorTokenStore,
  ) {
    this.delegates = delegates;
  }

  configured(id: ConnectorId): boolean {
    return this.delegates.get(id)?.configured(id) ?? false;
  }

  async authorize(accountId: string, id: ConnectorId): Promise<void> {
    const delegate = this.delegates.get(id);
    if (!delegate?.configured(id)) throw new ApiError("UNAVAILABLE");
    await delegate.authorize(accountId, id);
  }

  async revoke(accountId: string, id: ConnectorId): Promise<void> {
    const delegate = this.delegates.get(id);
    if (delegate?.revoke) await delegate.revoke(accountId, id);
  }

  async forget(accountId: string, id: ConnectorId): Promise<void> {
    const delegate = this.delegates.get(id);
    if (delegate?.forget) await delegate.forget(accountId, id);
    else if (delegate?.revoke) await delegate.revoke(accountId, id);
    // A provider switched off since linking still has its credential on file.
    else this.tokenStore?.delete(accountId, id);
  }

  hasCredential(accountId: string, id: ConnectorId): boolean {
    const delegate = this.delegates.get(id);
    return delegate?.hasCredential?.(accountId, id) ?? false;
  }

  async beginAuthorization(accountId: string, id: ConnectorId): Promise<ConnectorAuthorization> {
    const delegate = this.delegates.get(id);
    if (!delegate?.configured(id) || !delegate.beginAuthorization) {
      throw new ApiError("UNAVAILABLE");
    }
    return delegate.beginAuthorization(accountId, id);
  }

  async completeAuthorization(
    state: string,
    code: string,
    scope: string | undefined,
  ): Promise<CompletedConnectorAuthorization> {
    const completers = [...new Set(this.delegates.values())].filter(
      (delegate) => delegate.completeAuthorization,
    );
    if (completers.length !== 1) throw new ApiError("UNAVAILABLE");
    return completers[0].completeAuthorization!(state, code, scope);
  }

  async accessToken(accountId: string, id: ConnectorId): Promise<string> {
    const delegate = this.delegates.get(id);
    if (!delegate?.accessToken) throw new ApiError("UNAVAILABLE");
    return delegate.accessToken(accountId, id);
  }
}

export function createConnectorAuthorizer(config: ApiConfiguration): ConnectorAuthorizer {
  const googleConfigured = !!(
    config.GOOGLE_CONNECTOR_CLIENT_ID &&
    config.GOOGLE_CONNECTOR_CLIENT_SECRET &&
    config.GOOGLE_CONNECTOR_CALLBACK_URL
  );
  const context7Configured = !!config.CONTEXT7_CONNECTOR_API_KEY;
  // A token store left from an earlier setup is still opened, so deletion can empty it.
  const storeConfigured = !!(config.CONNECTOR_TOKEN_STORE && config.CONNECTOR_TOKEN_ENCRYPTION_KEY);
  if (!googleConfigured && !context7Configured && !storeConfigured) {
    return new UnavailableConnectorAuthorizer();
  }
  if (!config.CONNECTOR_TOKEN_STORE || !config.CONNECTOR_TOKEN_ENCRYPTION_KEY) {
    throw new Error("Connector authorizers require encrypted token storage");
  }
  const tokenStore = new EncryptedConnectorTokenStore(
    config.CONNECTOR_TOKEN_STORE,
    config.CONNECTOR_TOKEN_ENCRYPTION_KEY,
  );
  const delegates = new Map<ConnectorId, ConnectorAuthorizer>();
  if (googleConfigured) {
    const google = new GoogleConnectorAuthorizer({
      clientId: config.GOOGLE_CONNECTOR_CLIENT_ID!,
      clientSecret: config.GOOGLE_CONNECTOR_CLIENT_SECRET!,
      callbackUrl: config.GOOGLE_CONNECTOR_CALLBACK_URL!,
      tokenStore,
    });
    delegates.set("google-drive", google);
    delegates.set("google-calendar", google);
  }
  if (context7Configured) {
    delegates.set(
      "context7",
      new Context7ConnectorAuthorizer({
        apiKey: config.CONTEXT7_CONNECTOR_API_KEY!,
        tokenStore,
      }),
    );
  }
  return new ConfiguredConnectorAuthorizer(delegates, tokenStore);
}
