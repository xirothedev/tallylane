import { z } from "zod";

const shortText = z.string().trim().min(1).max(160);
const draftText = z.string().trim().min(1).max(1_500);
const locale = z.enum(["vi", "vi-VN", "en", "en-US"]);

const input = z.discriminatedUnion("operation", [
  z.strictObject({
    operation: z.literal("draft"),
    locale,
    answers: z.array(draftText).min(1).max(4),
  }),
  z.strictObject({
    operation: z.literal("revise"),
    locale,
    title: shortText,
    instructions: draftText,
    request: draftText,
  }),
]);

export const cloudAutomationRequestSchema = z.strictObject({
  input,
  consent: z.strictObject({
    provider: z.string().regex(/^[a-z0-9][a-z0-9_-]{0,63}$/),
    approved: z.boolean(),
  }),
});

export const cloudAutomationReplySchema = z.discriminatedUnion("kind", [
  z.strictObject({ kind: z.literal("question"), question: draftText }),
  z.strictObject({ kind: z.literal("draft"), title: shortText, instructions: draftText }),
]);

export type CloudAutomationRequest = z.infer<typeof cloudAutomationRequestSchema>;
export type CloudAutomationInput = z.infer<typeof input>;
