import { Inject, Injectable } from "@nestjs/common";
import { S3Client } from "bun";
import { API_CONFIGURATION, type ApiConfiguration } from "../configuration.js";
import { ApiError } from "../http/api-error.filter.js";

export const maxCiphertext = 256 * 1024;
export const writeLease = 30_000;

@Injectable()
export class EncryptedObjectStore {
  private readonly client?: S3Client;
  constructor(@Inject(API_CONFIGURATION) config: ApiConfiguration) {
    if (config.SYNC_S3_ENDPOINT) {
      this.client = new S3Client({
        endpoint: config.SYNC_S3_ENDPOINT,
        bucket: config.SYNC_S3_BUCKET,
        accessKeyId: config.SYNC_S3_ACCESS_KEY,
        secretAccessKey: config.SYNC_S3_SECRET_KEY,
        region: "us-east-1",
      });
    }
  }

  requireEnabled() {
    if (!this.client) throw new ApiError("UNAVAILABLE");
    return this.client;
  }

  get enabled() {
    return this.client !== undefined;
  }

  async put(key: string, data: Uint8Array<ArrayBuffer>, deadline: Date) {
    const client = this.requireEnabled();
    try {
      const expiresIn = Math.min(10, Math.floor((deadline.getTime() - Date.now()) / 1_000) - 6);
      if (expiresIn < 1) throw new ApiError("CONFLICT");
      const url = client.presign(key, { method: "PUT", expiresIn });
      if (Date.now() + 6_000 >= deadline.getTime()) throw new ApiError("CONFLICT");
      const result = await fetch(url, {
        method: "PUT",
        body: data,
        redirect: "error",
        signal: AbortSignal.timeout(5_000),
      });
      await result.body?.cancel();
      if (!result.ok) throw new ApiError("UNAVAILABLE");
    } catch (error) {
      if (error instanceof ApiError) throw error;
      throw new ApiError("UNAVAILABLE");
    }
  }

  async read(key: string) {
    const client = this.requireEnabled();
    try {
      const file = client.file(key);
      const stat = await file.stat();
      if (stat.size > maxCiphertext) throw new ApiError("UNAVAILABLE");
      return Buffer.from(await file.arrayBuffer());
    } catch {
      throw new ApiError("UNAVAILABLE");
    }
  }

  async purgeAccount(accountId: string, signal: AbortSignal) {
    if (!this.client) return;
    const prefix = `v1/${accountId}/`;
    for (let pass = 0; pass < 8; pass++) {
      signal.throwIfAborted();
      const { contents } = await this.client.list({ prefix, maxKeys: 32 });
      if (!contents?.length) return;
      for (const item of contents) {
        signal.throwIfAborted();
        if (!item.key?.startsWith(prefix)) throw new Error("Unexpected object prefix");
        await this.client.delete(item.key);
      }
    }
    throw new Error("Account purge needs another attempt");
  }

  async delete(key: string) {
    await this.requireEnabled().delete(key);
  }
}
