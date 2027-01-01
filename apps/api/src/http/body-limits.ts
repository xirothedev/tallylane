import type { IncomingMessage } from "node:http";
import { API_ROUTES } from "@tallylane/contracts";

export const DEFAULT_BODY_LIMIT = "16kb";

/** Account records hold chats and documents; attachments arrive as base64 text. A SePay webhook has two 8,192-character texts. */
export const LARGER_BODY_LIMITS = [
  { prefix: API_ROUTES.accountData, limit: "1mb" },
  { prefix: API_ROUTES.attachment.replace("/:id", ""), limit: "4300kb" },
  { prefix: API_ROUTES.manualTransactions, limit: "64kb" },
  { prefix: API_ROUTES.sepayWebhook.replace("/:token", ""), limit: "64kb" },
] as const;

/** Matches a JSON request at or below `prefix`; anything else falls to the default parser. */
export function jsonUnder(prefix: string) {
  return (request: IncomingMessage) => {
    const path = request.url?.split("?", 1)[0] ?? "";
    const type = request.headers["content-type"]?.split(";", 1)[0]?.trim().toLowerCase();
    return type === "application/json" && (path === prefix || path.startsWith(`${prefix}/`));
  };
}
