import { Controller, Get, Inject, Res } from "@nestjs/common";
import type { NodeResponse } from "@nestjs/platform-node";
import { ApiResponse, ApiTags } from "@nestjs/swagger";
import { API_ROUTES } from "@tallylane/contracts";
import { API_CONFIGURATION, type ApiConfiguration } from "../configuration.js";
import { ApiError } from "../http/api-error.filter.js";
import { ApiFailures } from "../http/openapi-response.js";
import { Anonymous } from "../identity/access.guard.js";
import { newCredential } from "../identity/credentials.js";

const google = "https://accounts.google.com/gsi/";

@Controller()
@ApiTags("Staff")
export class StaffGoogleController {
  constructor(@Inject(API_CONFIGURATION) private readonly config: ApiConfiguration) {}

  @Anonymous()
  @Get(API_ROUTES.staffGoogleStart)
  @ApiResponse({
    status: 200,
    description: "Staff sign-in page using the App's Google client",
    content: { "text/html": { schema: { type: "string" } } },
    headers: { "Cache-Control": { schema: { type: "string", enum: ["no-store"] } } },
  })
  @ApiFailures(429, 503)
  page(@Res() response: NodeResponse) {
    const clientId = this.config.GOOGLE_CLIENT_ID;
    if (!clientId || !this.config.ADMIN_EMAILS.length) throw new ApiError("UNAVAILABLE");
    const nonce = newCredential();
    response.setHeader("Content-Type", "text/html; charset=utf-8");
    response.setHeader("Cache-Control", "no-store");
    // Google checks the page origin, so the referrer cannot be removed entirely.
    response.setHeader("Referrer-Policy", "strict-origin-when-cross-origin");
    response.setHeader("Cross-Origin-Opener-Policy", "same-origin-allow-popups");
    response.setHeader(
      "Content-Security-Policy",
      [
        "default-src 'none'",
        `script-src 'nonce-${nonce}' ${google}client`,
        `style-src 'unsafe-inline' ${google}style`,
        `frame-src ${google}`,
        `connect-src 'self' ${google}`,
        "base-uri 'none'",
        "form-action 'none'",
        "frame-ancestors 'none'",
      ].join("; "),
    );
    response.end(signInPage(clientId, nonce));
  }
}

// Relative to the page, so the calls keep a proxy's path prefix such as `/api`.
function sibling(route: string) {
  return route.slice(route.lastIndexOf("/") + 1);
}

function signInPage(clientId: string, nonce: string) {
  return `<!doctype html>
<html lang="vi">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Tallylane · Đăng nhập quản trị</title>
<h1>Đăng nhập quản trị Tallylane</h1>
<div id="button"></div>
<p id="status" role="status">Đang chuẩn bị…</p>
<textarea id="token" aria-label="Mã phiên quản trị" rows="3" cols="60" readonly hidden></textarea>
<script src="${google}client" nonce="${nonce}"></script>
<script nonce="${nonce}">
const show = (text) => (document.getElementById("status").textContent = text);
async function post(path, body) {
  const response = await fetch(path, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  if (!response.ok) throw new Error(String(response.status));
  return response.json();
}
addEventListener("load", async () => {
  try {
    const challenge = await post(${JSON.stringify(sibling(API_ROUTES.staffChallenge))}, {});
    google.accounts.id.initialize({
      client_id: ${JSON.stringify(clientId)},
      nonce: challenge.nonce,
      callback: async ({ credential }) => {
        try {
          const session = await post(${JSON.stringify(sibling(API_ROUTES.staffExchange))}, {
            challengeId: challenge.challengeId,
            proof: credential,
          });
          const token = document.getElementById("token");
          token.value = session.accessToken;
          token.hidden = false;
          show("Đã đăng nhập. Mã phiên dùng được trong 15 phút.");
        } catch {
          show("Tài khoản này không có quyền quản trị, hoặc phiên đã hết hạn. Tải lại trang để thử lại.");
        }
      },
    });
    google.accounts.id.renderButton(document.getElementById("button"), { theme: "outline" });
    show("");
  } catch {
    show("Không mở được đăng nhập. Tải lại trang để thử lại.");
  }
});
</script>
</html>
`;
}
