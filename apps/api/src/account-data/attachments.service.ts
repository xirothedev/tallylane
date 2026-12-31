import { Injectable } from "@nestjs/common";
import { and } from "@prisma/orm-postgres/orm-client";
import type { Attachment, AttachmentUpload } from "@tallylane/contracts";
import { Database } from "../database.js";
import { ApiError } from "../http/api-error.filter.js";
import type { SessionPrincipal } from "../identity/identity.service.js";

@Injectable()
export class AttachmentsService {
  constructor(private readonly db: Database) {}

  /** Stores a file once; repeating the same upload is harmless and contents never change. */
  async put(session: SessionPrincipal, id: string, input: AttachmentUpload): Promise<void> {
    const existing = await this.find(session, id);
    if (existing) {
      if (existing.contents !== input.contentsBase64) throw new ApiError("CONFLICT");
      return;
    }
    await this.db.orm.public.AccountAttachment.create({
      accountId: session.accountId,
      attachmentId: id,
      contents: input.contentsBase64,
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
