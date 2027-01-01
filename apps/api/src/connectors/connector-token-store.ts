import { createCipheriv, createDecipheriv, randomBytes } from "node:crypto";
import { chmodSync, mkdirSync, readFileSync, renameSync, unlinkSync, writeFileSync } from "node:fs";
import { dirname } from "node:path";
import type { ConnectorId } from "@tallylane/contracts";
import { z } from "zod";
import { isConnectorId } from "./connector-catalog.js";

const googleCredentialSchema = z.strictObject({
  provider: z.literal("google"),
  accessToken: z.string().min(1).max(4096),
  refreshToken: z.string().min(1).max(4096),
  scopes: z.array(z.string().min(1).max(256)).max(16),
  expiresAt: z.iso.datetime(),
  tokenType: z.literal("Bearer"),
});

const context7CredentialSchema = z.strictObject({
  provider: z.literal("context7"),
  apiKey: z.string().min(1).max(512),
  scopes: z.array(z.string().min(1).max(80)).max(8),
});

const credentialSchema = z.discriminatedUnion("provider", [
  googleCredentialSchema,
  context7CredentialSchema,
]);

export type StoredConnectorCredential = z.infer<typeof credentialSchema>;
export type GoogleConnectorCredential = z.infer<typeof googleCredentialSchema>;
export type Context7ConnectorCredential = z.infer<typeof context7CredentialSchema>;

type CiphertextRecord = {
  iv: string;
  tag: string;
  ciphertext: string;
};

type StoredTokenFile = {
  version: 1;
  entries: Record<string, Record<string, CiphertextRecord>>;
};

const encryptionKeyPattern = /^[a-f0-9]{64}$/;

export class EncryptedConnectorTokenStore {
  private readonly key: Buffer;
  private readonly storePath: string;
  private readonly entries = new Map<string, Map<ConnectorId, StoredConnectorCredential>>();

  constructor(storePath: string, encryptionKeyHex: string) {
    if (!encryptionKeyPattern.test(encryptionKeyHex)) {
      throw new Error("Connector token encryption key must be 32-byte hexadecimal");
    }
    this.storePath = storePath;
    this.key = Buffer.from(encryptionKeyHex, "hex");
    this.load();
  }

  get(accountId: string, id: ConnectorId): StoredConnectorCredential | undefined {
    return this.entries.get(accountId)?.get(id);
  }

  has(accountId: string, id: ConnectorId): boolean {
    return this.get(accountId, id) !== undefined;
  }

  set(accountId: string, id: ConnectorId, credential: StoredConnectorCredential): void {
    const parsed = credentialSchema.parse(credential);
    const account =
      this.entries.get(accountId) ?? new Map<ConnectorId, StoredConnectorCredential>();
    account.set(id, parsed);
    this.entries.set(accountId, account);
    this.save();
  }

  delete(accountId: string, id: ConnectorId): void {
    const account = this.entries.get(accountId);
    if (!account?.delete(id)) return;
    if (account.size === 0) this.entries.delete(accountId);
    this.save();
  }

  private load() {
    let parsed: unknown;
    try {
      parsed = JSON.parse(readFileSync(this.storePath, "utf8"));
    } catch {
      return;
    }
    if (
      typeof parsed !== "object" ||
      parsed === null ||
      !("version" in parsed) ||
      (parsed as { version?: unknown }).version !== 1 ||
      !("entries" in parsed) ||
      typeof (parsed as { entries?: unknown }).entries !== "object" ||
      (parsed as { entries?: unknown }).entries === null
    ) {
      return;
    }
    const rawEntries = (parsed as StoredTokenFile).entries;
    for (const [accountId, records] of Object.entries(rawEntries)) {
      if (typeof accountId !== "string" || typeof records !== "object" || records === null)
        continue;
      const account = new Map<ConnectorId, StoredConnectorCredential>();
      for (const [id, record] of Object.entries(records)) {
        if (!isConnectorId(id)) continue;
        const credential = this.decrypt(accountId, id, record);
        if (credential) account.set(id, credential);
      }
      if (account.size > 0) this.entries.set(accountId, account);
    }
  }

  private save() {
    const stored: StoredTokenFile = { version: 1, entries: {} };
    for (const [accountId, account] of this.entries) {
      stored.entries[accountId] = {};
      for (const [id, credential] of account) {
        stored.entries[accountId][id] = this.encrypt(accountId, id as ConnectorId, credential);
      }
    }
    const directory = dirname(this.storePath);
    mkdirSync(directory, { recursive: true, mode: 0o700 });
    const temporary = `${this.storePath}.${process.pid}.tmp`;
    try {
      writeFileSync(temporary, `${JSON.stringify(stored)}\n`, { mode: 0o600 });
      renameSync(temporary, this.storePath);
      chmodSync(this.storePath, 0o600);
    } catch (error) {
      try {
        unlinkSync(temporary);
      } catch {
        // The original store remains authoritative; never expose credentials in an error.
      }
      throw error;
    }
  }

  private encrypt(accountId: string, id: ConnectorId, credential: StoredConnectorCredential) {
    const iv = randomBytes(12);
    const cipher = createCipheriv("aes-256-gcm", this.key, iv, { authTagLength: 16 });
    cipher.setAAD(this.aad(accountId, id));
    const ciphertext = Buffer.concat([
      cipher.update(JSON.stringify(credential), "utf8"),
      cipher.final(),
    ]);
    return {
      iv: iv.toString("base64"),
      tag: cipher.getAuthTag().toString("base64"),
      ciphertext: ciphertext.toString("base64"),
    };
  }

  private decrypt(
    accountId: string,
    id: ConnectorId,
    record: unknown,
  ): StoredConnectorCredential | undefined {
    if (typeof record !== "object" || record === null) return;
    const { iv, tag, ciphertext } = record as Partial<CiphertextRecord>;
    if (
      typeof iv !== "string" ||
      typeof tag !== "string" ||
      typeof ciphertext !== "string" ||
      iv.length > 64 ||
      tag.length > 64 ||
      ciphertext.length > 16_384
    ) {
      return;
    }
    try {
      const decipher = createDecipheriv("aes-256-gcm", this.key, Buffer.from(iv, "base64"), {
        authTagLength: 16,
      });
      decipher.setAAD(this.aad(accountId, id));
      decipher.setAuthTag(Buffer.from(tag, "base64"));
      const plaintext = Buffer.concat([
        decipher.update(Buffer.from(ciphertext, "base64")),
        decipher.final(),
      ]).toString("utf8");
      return credentialSchema.parse(JSON.parse(plaintext));
    } catch {
      return;
    }
  }

  private aad(accountId: string, id: ConnectorId) {
    return Buffer.from(`connector-credential:v1:${accountId}:${id}`, "utf8");
  }
}
