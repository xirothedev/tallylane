import { isIP } from "node:net";

/**
 * The address rate limits count against. On Vercel the socket belongs to the platform, and the
 * platform writes the client's address into this header, replacing whatever the client sent.
 * Elsewhere a client could write the header itself, so it is ignored.
 */
export function clientAddress(behindVercel: boolean) {
  return (request: Record<string, unknown>): string => {
    const { headers, ip } = request as { headers: Record<string, unknown>; ip: string };
    const forwarded = behindVercel ? headers["x-vercel-forwarded-for"] : undefined;
    return typeof forwarded === "string" && isIP(forwarded) ? forwarded : ip;
  };
}
