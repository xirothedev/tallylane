import { Inject, Injectable } from "@nestjs/common";
import { and } from "@prisma/orm-postgres/orm-client";
import type { Attachment, AttachmentUpload } from "@tallylane/contracts";
import { API_CLOCK, type ApiClock } from "../configuration.js";
import { Database } from "../database.js";
import { ApiError } from "../http/api-error.filter.js";
import { retrySerializableTransaction } from "../identity/identity-transaction.js";
import type { SessionPrincipal } from "../identity/identity.service.js";
import { lockAccount } from "./account-lock.js";
import { ACCOUNT_ATTACHMENT_BYTE_LIMIT } from "./limits.js";

@Injectable()
export class AttachmentsService {
  constructor(
    private readonly db: Database,
    @Inject(API_CLOCK) private readonly clock: ApiClock,
  ) {}

  /** Stores a file once; repeating the same upload is harmless and contents never change. */
  async put(session: SessionPrincipal, id: string, input: AttachmentUpload): Promise<void> {
    await retrySerializableTransaction(this.db, async (tx) => {
      await lockAccount(tx, session, this.clock());
      const existing = await tx.orm.public.AccountAttachment.where({
        accountId: session.accountId,
        attachmentId: id,
      }).first();
      if (existing) {
        if (existing.contents !== input.contentsBase64) throw new ApiError("CONFLICT");
        return;
      }
      const usage = await tx.query(
        this.db.client.raw.sql`
          SELECT coalesce(sum(octet_length(contents)), 0)::int AS bytes
          FROM "public"."AccountAttachment" WHERE "accountId" = ${session.accountId}::uuid
        `
          .returnsRow({ bytes: "pg/int4@1" })
          .build(),
      );
      const [{ bytes }] = [...usage] as [{ bytes: number }];
      if (bytes + input.contentsBase64.length > ACCOUNT_ATTACHMENT_BYTE_LIMIT) {
        throw new ApiError("QUOTA_EXCEEDED");
      }
      await tx.orm.public.AccountAttachment.create({
        accountId: session.accountId,
        attachmentId: id,
        contents: input.contentsBase64,
      });
    });
  }

  async get(session: SessionPrincipal, id: string): Promise<Attachment> {
    const row = await this.find(session, id);
    if (!row) throw new ApiError("NOT_FOUND");
    return { id, contentsBase64: row.contents };
  }

  async remove(session: SessionPrincipal, id: string): Promise<void> {
    await this.scope(session, id).deleteAndCount();
  }

  private scope(session: SessionPrincipal, id: string) {
    return this.db.orm.public.AccountAttachment.where((row) =>
      and(row.accountId.eq(session.accountId), row.attachmentId.eq(id)),
    );
  }

  private find(session: SessionPrincipal, id: string) {
    return this.scope(session, id).first();
  }
}
