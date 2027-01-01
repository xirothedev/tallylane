import { z } from "zod";

/** Largest file an account may store; the base64 request must fit the host's body limit. */
export const ATTACHMENT_BYTE_LIMIT = 3 * 1_024 * 1_024;

export const attachmentRouteSchema = z.strictObject({ id: z.uuid() });
export type AttachmentRoute = z.infer<typeof attachmentRouteSchema>;

export const attachmentUploadSchema = z.strictObject({
  contentsBase64: z
    .base64()
    .min(4)
    .max(Math.ceil(ATTACHMENT_BYTE_LIMIT / 3) * 4),
});
export type AttachmentUpload = z.infer<typeof attachmentUploadSchema>;

export const attachmentSchema = z.strictObject({
  id: z.uuid(),
  contentsBase64: z.base64(),
});
export type Attachment = z.infer<typeof attachmentSchema>;
