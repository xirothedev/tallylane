import { createHash } from "node:crypto";
import { mkdtempSync, readFileSync, statSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { connectorConsentSchema } from "@tallylane/contracts";
import { describe, expect, it } from "vitest";
import { readConfiguration } from "../src/configuration.js";
import {
  ConfiguredConnectorAuthorizer,
  Context7ConnectorAuthorizer,
  GoogleConnectorAuthorizer,
  createConnectorAuthorizer,
  type ConnectorFetcher,
} from "../src/connectors/connector-authorizer.js";
import { ConnectorLinks } from "../src/connectors/connector-links.js";
import { EncryptedConnectorTokenStore } from "../src/connectors/connector-token-store.js";
import { ApiError } from "../src/http/api-error.filter.js";

const consent = connectorConsentSchema.parse({
  approved: true,
  disclosure: "connector-link-v1",
});
const encryptionKey = "a".repeat(64);
const driveScope = "https://www.googleapis.com/auth/drive.readonly";
const callbackUrl = "http://localhost:3000/v1/me/connectors/google/callback";

function jsonResponse(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

function temporaryStore(name: string) {
  const directory = mkdtempSync(join(tmpdir(), "tallylane-connector-authorizer-"));
  return {
    directory,
    linkStore: join(directory, "links.json"),
    tokenStore: join(directory, `${name}-tokens.json`),
  };
}

type RecordedRequest = {
  url: string;
  method: string;
  headers: Headers;
  body: string;
};

function recordingFetcher(responder: (request: RecordedRequest) => Response | Promise<Response>) {
  const requests: RecordedRequest[] = [];
  const fetcher: ConnectorFetcher = async (input, init) => {
    const request = {
      url: typeof input === "string" ? input : input instanceof URL ? input.href : input.url,
      method: init?.method ?? "GET",
      headers: new Headers(init?.headers),
      body: typeof init?.body === "string" ? init.body : "",
    };
    requests.push(request);
    return responder(request);
  };
  return { fetcher, requests };
}

function googleAuthorizer(
  tokenStore: EncryptedConnectorTokenStore,
  fetcher: ConnectorFetcher,
  clock: () => Date,
) {
  return new GoogleConnectorAuthorizer({
    clientId: "connector-client-id.apps.googleusercontent.com",
    clientSecret: "connector-client-secret",
    callbackUrl,
    tokenStore,
    clock,
    fetcher,
    tokenEndpoint: "https://oauth2.googleapis.com/token",
    revokeEndpoint: "https://oauth2.googleapis.com/revoke",
  });
}

describe("Google connector OAuth authorizer", () => {
  it("uses PKCE, stores encrypted tokens, refreshes, and revokes them", async () => {
    const stores = temporaryStore("google");
    const tokenStore = new EncryptedConnectorTokenStore(stores.tokenStore, encryptionKey);
    let now = new Date("2026-12-30T00:00:00.000Z");
    const { fetcher, requests } = recordingFetcher((request) => {
      if (request.url === "https://oauth2.googleapis.com/revoke") {
        return new Response("", { status: 200 });
      }
      const form = new URLSearchParams(request.body);
      if (form.get("grant_type") === "refresh_token") {
        return jsonResponse({
          access_token: "provider-access-refreshed",
          expires_in: 3600,
          scope: driveScope,
          token_type: "Bearer",
        });
      }
      return jsonResponse({
        access_token: "provider-access-secret",
        refresh_token: "provider-refresh-secret",
        expires_in: 3600,
        scope: driveScope,
        token_type: "Bearer",
      });
    });
    const authorizer = googleAuthorizer(tokenStore, fetcher, () => now);
    const started = await authorizer.beginAuthorization("account-a", "google-drive");
    const authorizationUrl = new URL(started.authorizationUrl);
    expect(authorizationUrl.origin + authorizationUrl.pathname).toBe(
      "https://accounts.google.com/o/oauth2/v2/auth",
    );
    expect(authorizationUrl.searchParams.get("client_id")).toBe(
      "connector-client-id.apps.googleusercontent.com",
    );
    expect(authorizationUrl.searchParams.get("redirect_uri")).toBe(callbackUrl);
    expect(authorizationUrl.searchParams.get("response_type")).toBe("code");
    expect(authorizationUrl.searchParams.get("scope")).toBe(driveScope);
    expect(authorizationUrl.searchParams.get("access_type")).toBe("offline");
    expect(authorizationUrl.searchParams.get("prompt")).toBe("consent");
    expect(authorizationUrl.searchParams.get("code_challenge_method")).toBe("S256");
    const state = authorizationUrl.searchParams.get("state") ?? "";
    const challenge = authorizationUrl.searchParams.get("code_challenge") ?? "";
    expect(state).toMatch(/^[A-Za-z0-9_-]{43}$/);
    expect(challenge).toMatch(/^[A-Za-z0-9_-]{43}$/);

    const completed = await authorizer.completeAuthorization(state, "provider-code", driveScope);
    expect(completed).toEqual({ accountId: "account-a", id: "google-drive" });
    expect(requests).toHaveLength(1);
    expect(requests[0]?.url).toBe("https://oauth2.googleapis.com/token");
    const exchangeForm = new URLSearchParams(requests[0]?.body);
    expect(exchangeForm.get("grant_type")).toBe("authorization_code");
    expect(exchangeForm.get("code")).toBe("provider-code");
    expect(exchangeForm.get("client_secret")).toBe("connector-client-secret");
    expect(exchangeForm.get("redirect_uri")).toBe(callbackUrl);
    const verifier = exchangeForm.get("code_verifier") ?? "";
    expect(createHash("sha256").update(verifier).digest("base64url")).toBe(challenge);
    await expect(
      authorizer.completeAuthorization(state, "replayed-code", driveScope),
    ).rejects.toMatchObject({ code: "UNAUTHORIZED" });
    expect(requests).toHaveLength(1);

    expect(authorizer.hasCredential("account-a", "google-drive")).toBe(true);
    const storedFile = readFileSync(stores.tokenStore, "utf8");
    expect(storedFile).not.toContain("provider-access-secret");
    expect(storedFile).not.toContain("provider-refresh-secret");
    expect(storedFile).not.toContain("connector-client-secret");
    expect(statSync(stores.tokenStore).mode & 0o777).toBe(0o600);
    const reloaded = new EncryptedConnectorTokenStore(stores.tokenStore, encryptionKey);
    expect(reloaded.get("account-a", "google-drive")).toMatchObject({
      provider: "google",
      accessToken: "provider-access-secret",
      refreshToken: "provider-refresh-secret",
      scopes: [driveScope],
    });
    expect(await authorizer.accessToken("account-a", "google-drive")).toBe(
      "provider-access-secret",
    );

    now = new Date("2026-12-30T01:00:01.000Z");
    expect(await authorizer.accessToken("account-a", "google-drive")).toBe(
      "provider-access-refreshed",
    );
    expect(requests).toHaveLength(2);
    const refreshForm = new URLSearchParams(requests[1]?.body);
    expect(refreshForm.get("grant_type")).toBe("refresh_token");
    expect(refreshForm.get("refresh_token")).toBe("provider-refresh-secret");
    expect(readFileSync(stores.tokenStore, "utf8")).not.toContain("provider-access-refreshed");

    await authorizer.revoke("account-a", "google-drive");
    expect(requests).toHaveLength(3);
    expect(requests[2]?.url).toBe("https://oauth2.googleapis.com/revoke");
    expect(new URLSearchParams(requests[2]?.body).get("token")).toBe("provider-refresh-secret");
    expect(authorizer.hasCredential("account-a", "google-drive")).toBe(false);
    expect(
      new EncryptedConnectorTokenStore(stores.tokenStore, encryptionKey).has(
        "account-a",
        "google-drive",
      ),
    ).toBe(false);
  });

  it("completes authorization when one provider serves multiple connector ids", async () => {
    const stores = temporaryStore("google-shared");
    const tokenStore = new EncryptedConnectorTokenStore(stores.tokenStore, encryptionKey);
    const { fetcher } = recordingFetcher(() =>
      jsonResponse({
        access_token: "provider-access-secret",
        refresh_token: "provider-refresh-secret",
        expires_in: 3600,
        scope: driveScope,
        token_type: "Bearer",
      }),
    );
    const google = googleAuthorizer(tokenStore, fetcher, () => new Date());
    const authorizer = new ConfiguredConnectorAuthorizer(
      new Map([
        ["google-drive", google],
        ["google-calendar", google],
      ]),
    );
    const started = await authorizer.beginAuthorization("account-a", "google-drive");
    const state = new URL(started.authorizationUrl).searchParams.get("state") ?? "";
    const completed = await authorizer.completeAuthorization(state, "provider-code", driveScope);
    expect(completed).toEqual({ accountId: "account-a", id: "google-drive" });
    expect(authorizer.hasCredential("account-a", "google-drive")).toBe(true);
  });

  it("rejects broadened scopes and missing refresh tokens without storing a link", async () => {
    for (const tokenResponse of [
      {
        access_token: "provider-access-secret",
        refresh_token: "provider-refresh-secret",
        expires_in: 3600,
        scope: `${driveScope} https://www.googleapis.com/auth/drive`,
        token_type: "Bearer",
      },
      {
        access_token: "provider-access-secret",
        expires_in: 3600,
        scope: driveScope,
        token_type: "Bearer",
      },
    ]) {
      const stores = temporaryStore("google-invalid");
      const tokenStore = new EncryptedConnectorTokenStore(stores.tokenStore, encryptionKey);
      const { fetcher, requests } = recordingFetcher((request) => {
        if (request.url === "https://oauth2.googleapis.com/revoke") {
          return new Response("", { status: 200 });
        }
        return jsonResponse(tokenResponse);
      });
      const authorizer = googleAuthorizer(tokenStore, fetcher, () => new Date());
      const started = await authorizer.beginAuthorization("account-a", "google-calendar");
      const state = new URL(started.authorizationUrl).searchParams.get("state") ?? "";
      await expect(
        authorizer.completeAuthorization(
          state,
          "provider-code",
          "https://www.googleapis.com/auth/calendar.readonly",
        ),
      ).rejects.toMatchObject({ code: "UNAVAILABLE" });
      expect(authorizer.hasCredential("account-a", "google-calendar")).toBe(false);
      expect(requests.some((request) => request.url.endsWith("/revoke"))).toBe(true);
    }
  });

  it("rejects unknown or mismatched callback state before contacting Google", async () => {
    const stores = temporaryStore("google-state");
    const tokenStore = new EncryptedConnectorTokenStore(stores.tokenStore, encryptionKey);
    const { fetcher, requests } = recordingFetcher(() => jsonResponse({}));
    const authorizer = googleAuthorizer(tokenStore, fetcher, () => new Date());
    await expect(
      authorizer.completeAuthorization("x".repeat(43), "provider-code", driveScope),
    ).rejects.toMatchObject({ code: "UNAUTHORIZED" });
    const started = await authorizer.beginAuthorization("account-a", "google-drive");
    const state = new URL(started.authorizationUrl).searchParams.get("state") ?? "";
    await expect(
      authorizer.completeAuthorization(
        state,
        "provider-code",
        "https://www.googleapis.com/auth/calendar.readonly",
      ),
    ).rejects.toMatchObject({ code: "UNAVAILABLE" });
    expect(requests).toHaveLength(0);
  });
});

describe("forgetting a deleted account", () => {
  it("drops the credential and link even when Google cannot revoke it", async () => {
    const stores = temporaryStore("forget");
    const tokenStore = new EncryptedConnectorTokenStore(stores.tokenStore, encryptionKey);
    const now = new Date("2026-12-30T00:00:00.000Z");
    tokenStore.set("account-a", "google-drive", {
      provider: "google",
      accessToken: "access",
      refreshToken: "refresh",
      scopes: [driveScope],
      expiresAt: new Date(now.getTime() + 3_600_000).toISOString(),
      tokenType: "Bearer",
    });
    writeFileSync(stores.linkStore, JSON.stringify({ "account-a": ["google-drive"] }));
    const { fetcher, requests } = recordingFetcher(() => new Response("", { status: 500 }));
    const google = googleAuthorizer(tokenStore, fetcher, () => now);
    const authorizer = new ConfiguredConnectorAuthorizer(new Map([["google-drive", google]]));

    await new ConnectorLinks(authorizer, stores.linkStore).forget("account-a");

    expect(requests).toHaveLength(1);
    expect(
      new EncryptedConnectorTokenStore(stores.tokenStore, encryptionKey).has(
        "account-a",
        "google-drive",
      ),
    ).toBe(false);
    expect(JSON.parse(readFileSync(stores.linkStore, "utf8"))).toEqual({});
  });
});

describe("forgetting with a failing connector", () => {
  it("still tries the others and drops a switched-off provider's credential", async () => {
    const stores = temporaryStore("forget-failing");
    const tokenStore = new EncryptedConnectorTokenStore(stores.tokenStore, encryptionKey);
    tokenStore.set("account-a", "context7", {
      provider: "context7",
      apiKey: "key",
      scopes: ["docs.read"],
    });
    writeFileSync(stores.linkStore, JSON.stringify({ "account-a": ["context7"] }));
    const failing = {
      configured: () => true,
      authorize: async () => {},
      forget: async () => {
        throw new Error("store unavailable");
      },
    };
    const authorizer = new ConfiguredConnectorAuthorizer(
      new Map([["google-drive", failing]]),
      tokenStore,
    );

    await expect(
      new ConnectorLinks(authorizer, stores.linkStore).forget("account-a"),
    ).rejects.toThrow("store unavailable");

    expect(tokenStore.has("account-a", "context7")).toBe(false);
    expect(JSON.parse(readFileSync(stores.linkStore, "utf8"))).toEqual({});
  });
});

describe("Context7 connector authorizer", () => {
  it("verifies the provider key before linking and clears the encrypted key on revoke", async () => {
    const stores = temporaryStore("context7");
    const tokenStore = new EncryptedConnectorTokenStore(stores.tokenStore, encryptionKey);
    const { fetcher, requests } = recordingFetcher((request) => {
      expect(request.headers.get("authorization")).toBe("Bearer ctx7-provider-secret");
      return jsonResponse({ results: [{ id: "/vercel/next.js" }] });
    });
    const context7 = new Context7ConnectorAuthorizer({
      apiKey: "ctx7-provider-secret",
      tokenStore,
      fetcher,
    });
    const authorizer = new ConfiguredConnectorAuthorizer(new Map([["context7", context7]]));
    const links = new ConnectorLinks(authorizer, stores.linkStore);
    expect(links.list("account-a").connectors.find((item) => item.id === "context7")?.status).toBe(
      "unlinked",
    );
    expect((await links.link("account-a", "context7", consent)).status).toBe("linked");
    expect(requests).toHaveLength(1);
    expect(requests[0]?.url).toBe(
      "https://context7.com/api/v2/libs/search?libraryName=next.js&query=setup",
    );
    expect(links.skills("account-a").skills).toEqual([
      { id: "context7-docs", connectorId: "context7", title: "Context7 docs" },
    ]);
    const storedFile = readFileSync(stores.tokenStore, "utf8");
    expect(storedFile).not.toContain("ctx7-provider-secret");
    expect(await authorizer.accessToken("account-a", "context7")).toBe("ctx7-provider-secret");
    expect(
      new ConnectorLinks(authorizer, stores.linkStore).skills("account-a").skills,
    ).toHaveLength(1);
    expect((await links.revoke("account-a", "context7")).status).toBe("unlinked");
    expect(links.skills("account-a").skills).toEqual([]);
    expect(
      new EncryptedConnectorTokenStore(stores.tokenStore, encryptionKey).has(
        "account-a",
        "context7",
      ),
    ).toBe(false);
  });

  it("does not link or store a credential when Context7 rejects the key", async () => {
    const stores = temporaryStore("context7-rejected");
    const tokenStore = new EncryptedConnectorTokenStore(stores.tokenStore, encryptionKey);
    const { fetcher, requests } = recordingFetcher(() => jsonResponse({}, 401));
    const context7 = new Context7ConnectorAuthorizer({
      apiKey: "ctx7-invalid-secret",
      tokenStore,
      fetcher,
    });
    const authorizer = new ConfiguredConnectorAuthorizer(new Map([["context7", context7]]));
    const links = new ConnectorLinks(authorizer, stores.linkStore);
    await expect(links.link("account-a", "context7", consent)).rejects.toBeInstanceOf(ApiError);
    expect(requests).toHaveLength(1);
    expect(links.list("account-a").connectors.find((item) => item.id === "context7")?.status).toBe(
      "unlinked",
    );
    expect(links.skills("account-a").skills).toEqual([]);
    expect(tokenStore.has("account-a", "context7")).toBe(false);
  });
});

describe("connector authorizer storage and configuration", () => {
  it("fails closed when encrypted credentials are missing or corrupt", async () => {
    const stores = temporaryStore("corrupt");
    const tokenStore = new EncryptedConnectorTokenStore(stores.tokenStore, encryptionKey);
    const context7 = new Context7ConnectorAuthorizer({
      apiKey: "ctx7-provider-secret",
      tokenStore,
      fetcher: async () => jsonResponse({ results: [{ id: "/vercel/next.js" }] }),
    });
    const authorizer = new ConfiguredConnectorAuthorizer(new Map([["context7", context7]]));
    const links = new ConnectorLinks(authorizer, stores.linkStore);
    await links.link("account-a", "context7", consent);
    writeFileSync(stores.tokenStore, "{corrupt");
    const reopenedStore = new EncryptedConnectorTokenStore(stores.tokenStore, encryptionKey);
    const reopenedAuthorizer = new ConfiguredConnectorAuthorizer(
      new Map([
        [
          "context7",
          new Context7ConnectorAuthorizer({
            apiKey: "ctx7-provider-secret",
            tokenStore: reopenedStore,
            fetcher: async () => jsonResponse({ results: [{ id: "/vercel/next.js" }] }),
          }),
        ],
      ]),
    );
    const reopenedLinks = new ConnectorLinks(reopenedAuthorizer, stores.linkStore);
    expect(
      reopenedLinks.list("account-a").connectors.find((item) => item.id === "context7")?.status,
    ).toBe("unlinked");
    expect(reopenedLinks.skills("account-a").skills).toEqual([]);
  });

  it("requires separate connector OAuth credentials and encrypted storage", () => {
    const directory = mkdtempSync(join(tmpdir(), "tallylane-connector-config-"));
    const base = {
      API_ENV: "test",
      DATABASE_URL: "postgresql://tallylane_test:tallylane_test@127.0.0.1:55432/tallylane_test",
      GOOGLE_CONNECTOR_CLIENT_ID: "123-connector.apps.googleusercontent.com",
      GOOGLE_CONNECTOR_CLIENT_SECRET: "connector-secret",
      GOOGLE_CONNECTOR_CALLBACK_URL: callbackUrl,
      CONTEXT7_CONNECTOR_API_KEY: "ctx7-provider-secret",
      CONNECTOR_LINK_STORE: join(directory, "links.json"),
      CONNECTOR_TOKEN_STORE: join(directory, "tokens.json"),
      CONNECTOR_TOKEN_ENCRYPTION_KEY: encryptionKey,
    };
    const config = readConfiguration(base);
    expect(config.GOOGLE_CONNECTOR_CLIENT_ID).toBe(base.GOOGLE_CONNECTOR_CLIENT_ID);
    const authorizer = createConnectorAuthorizer(config);
    expect(authorizer.configured("google-drive")).toBe(true);
    expect(authorizer.configured("google-calendar")).toBe(true);
    expect(authorizer.configured("context7")).toBe(true);
    expect(
      createConnectorAuthorizer(
        readConfiguration({
          API_ENV: "test",
          DATABASE_URL: base.DATABASE_URL,
        }),
      ).configured("context7"),
    ).toBe(false);

    expect(() => readConfiguration({ ...base, GOOGLE_CONNECTOR_CLIENT_SECRET: undefined })).toThrow(
      "separate client",
    );
    expect(() =>
      readConfiguration({
        ...base,
        GOOGLE_CONNECTOR_CALLBACK_URL: "http://localhost:3000/v1/admin/auth/google/callback",
      }),
    ).toThrow("separate client");
    expect(() => readConfiguration({ ...base, CONNECTOR_TOKEN_STORE: undefined })).toThrow(
      "Connector token storage requires both",
    );
    expect(() =>
      readConfiguration({
        ...base,
        CONNECTOR_TOKEN_STORE: undefined,
        CONNECTOR_TOKEN_ENCRYPTION_KEY: undefined,
      }),
    ).toThrow("Configured connectors require encrypted token storage");
    expect(() =>
      readConfiguration({
        ...base,
        GOOGLE_CONNECTOR_CLIENT_ID: "123-app.apps.googleusercontent.com",
        GOOGLE_CLIENT_ID: "123-app.apps.googleusercontent.com",
      }),
    ).toThrow("separate client");
    expect(() => readConfiguration({ ...base, CONNECTOR_TOKEN_ENCRYPTION_KEY: "short" })).toThrow(
      "Invalid API configuration",
    );
  });
});
