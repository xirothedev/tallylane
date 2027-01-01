import { z } from "zod";

export const AUTOMATION_TITLE_MAX = 160;
export const AUTOMATION_TEXT_MAX = 1_500;
const shortText = z.string().trim().min(1).max(AUTOMATION_TITLE_MAX);
const draftText = z.string().trim().min(1).max(AUTOMATION_TEXT_MAX);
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

/** The company that receives the text, as disclosed to the person before each request. */
export const cloudAutomationProviderSchema = z.strictObject({
  name: z.string().trim().min(1).max(80),
  host: z.string().min(1).max(255),
});

export type CloudAutomationProvider = z.infer<typeof cloudAutomationProviderSchema>;

export const cloudAutomationRequestSchema = z.strictObject({
  input,
  consent: z.strictObject({
    provider: cloudAutomationProviderSchema,
    approved: z.boolean(),
  }),
});

export const cloudAutomationReplySchema = z.discriminatedUnion("kind", [
  z.strictObject({ kind: z.literal("question"), question: draftText }),
  z.strictObject({ kind: z.literal("draft"), title: shortText, instructions: draftText }),
]);

export type CloudAutomationRequest = z.infer<typeof cloudAutomationRequestSchema>;
export type CloudAutomationInput = z.infer<typeof input>;

export const cloudAutomationPreviewSchema = z.strictObject({
  kind: z.enum(["question", "draft"]).optional(),
  question: z.string().optional(),
  title: z.string().optional(),
  instructions: z.string().optional(),
});

export const cloudAutomationStreamEventSchema = z.discriminatedUnion("type", [
  z.strictObject({ type: z.literal("partial"), reply: cloudAutomationPreviewSchema }),
  z.strictObject({ type: z.literal("final"), reply: cloudAutomationReplySchema }),
  z.strictObject({ type: z.literal("error"), code: z.literal("UNAVAILABLE") }),
]);

export type CloudAutomationReply = z.infer<typeof cloudAutomationReplySchema>;
export type CloudAutomationPreview = z.infer<typeof cloudAutomationPreviewSchema>;
export type CloudAutomationStreamEvent = z.infer<typeof cloudAutomationStreamEventSchema>;
