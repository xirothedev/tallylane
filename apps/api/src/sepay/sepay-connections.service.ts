import { Inject, Injectable } from "@nestjs/common";
import {
  sepayConnectionCredentialsSchema,
  sepayConnectionListSchema,
  API_ROUTES,
} from "@tallylane/contracts";
import { timingSafeEqual } from "node:crypto";
import {
  API_CLOCK,
  API_CONFIGURATION,
  type ApiClock,
  type ApiConfiguration,
} from "../configuration.js";
import { ApiError } from "../http/api-error.filter.js";
import { credentialHash, newCredential } from "../identity/credentials.js";
import type { SessionPrincipal } from "../identity/identity.service.js";
import { SEPAY_STORE, type SepayConnectionRecord, type SepayStore } from "./sepay.store.js";

type IssuedSepayCredentials = {
  apiKey: string;
  apiKeyHash: string;
  webhookTokenHash: string;
  webhookUrl: string;
};

function toConnectionSummary(row: SepayConnectionRecord) {
  return {
    id: row.id,
    label: row.label,
    status: row.revokedAt ? ("revoked" as const) : ("active" as const),
    createdAt: row.createdAt.toISOString(),
    rotatedAt: row.rotatedAt?.toISOString() ?? null,
    revokedAt: row.revokedAt?.toISOString() ?? null,
    lastWebhookAt: row.lastWebhookAt?.toISOString() ?? null,
  };
}

function toCredentialsResponse(connection: SepayConnectionRecord, issued: IssuedSepayCredentials) {
  return sepayConnectionCredentialsSchema.parse({
    connection: toConnectionSummary(connection),
    webhookUrl: issued.webhookUrl,
    apiKey: issued.apiKey,
  });
}

/** Concatenates, so a path prefix in the public address such as `/api` is kept. */
export function sepayWebhookUrl(base: string, token: string) {
  const prefix = base.replace(/\/$/, "");
  return new URL(`${prefix}${API_ROUTES.sepayWebhook.replace(":token", token)}`).toString();
}

@Injectable()
export class SepayConnections {
  constructor(
    @Inject(SEPAY_STORE) private readonly store: SepayStore,
    @Inject(API_CLOCK) private readonly clock: ApiClock,
    @Inject(API_CONFIGURATION) private readonly config: ApiConfiguration,
  ) {}

  async list(session: SessionPrincipal) {
    const connections = await this.store.listConnections(session.accountId);
    return sepayConnectionListSchema.parse({
      connections: connections.map(toConnectionSummary),
    });
  }

  async create(session: SessionPrincipal, input: { label?: string }, fallbackOrigin: string) {
    const now = this.clock();
    const issued = await this.issueCredentials(fallbackOrigin);
    const connection = await this.store.createConnection({
      accountId: session.accountId,
      label: input.label ?? "SePay",
      webhookTokenHash: issued.webhookTokenHash,
      apiKeyHash: issued.apiKeyHash,
      createdAt: now,
    });
    return toCredentialsResponse(connection, issued);
  }

  async rotate(session: SessionPrincipal, id: string, fallbackOrigin: string) {
    const existing = await this.store.findConnection(session.accountId, id);
    if (!existing) throw new ApiError("NOT_FOUND");
    if (existing.revokedAt) throw new ApiError("CONFLICT");
    const issued = await this.issueCredentials(fallbackOrigin);
    const updated = await this.store.rotateConnection(
      session.accountId,
      id,
      {
        webhookTokenHash: issued.webhookTokenHash,
        apiKeyHash: issued.apiKeyHash,
      },
      this.clock(),
    );
    if (!updated) throw new ApiError("CONFLICT");
    return toCredentialsResponse(updated, issued);
  }

  async revoke(session: SessionPrincipal, id: string) {
    const existing = await this.store.findConnection(session.accountId, id);
    if (!existing) throw new ApiError("NOT_FOUND");
    if (existing.revokedAt) return;
    const revoked = await this.store.revokeConnection(session.accountId, id, this.clock());
    if (revoked === 0) {
      const current = await this.store.findConnection(session.accountId, id);
      if (!current) throw new ApiError("NOT_FOUND");
      if (!current.revokedAt) throw new ApiError("CONFLICT");
    }
  }

  async authenticateWebhook(token: string, apiKey: string): Promise<SepayConnectionRecord> {
    const connection = await this.store.findConnectionByWebhookTokenHash(
      await credentialHash(token),
    );
    if (!connection || connection.revokedAt) throw new ApiError("UNAUTHORIZED");
    const expected = Buffer.from(connection.apiKeyHash, "hex");
    const actual = Buffer.from(await credentialHash(apiKey), "hex");
    if (actual.length !== expected.length || !timingSafeEqual(actual, expected)) {
      throw new ApiError("UNAUTHORIZED");
    }
    return connection;
  }

  private async issueCredentials(fallbackOrigin: string): Promise<IssuedSepayCredentials> {
    const token = newCredential();
    const apiKey = `sepay_${newCredential()}`;
    const [webhookTokenHash, apiKeyHash] = await Promise.all([
      credentialHash(token),
      credentialHash(apiKey),
    ]);
    const webhookUrl = sepayWebhookUrl(this.config.API_PUBLIC_URL ?? fallbackOrigin, token);
    return { apiKey, apiKeyHash, webhookTokenHash, webhookUrl };
  }
}
