// Fills one synthetic dev account on a local API with rich, repeatable test data.
// Run from apps/api against a running development server: `bun run seed:dev`.
import { chmod, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import {
  accountDataRecordListSchema,
  challengeResponseSchema,
  sepayConnectionCredentialsSchema,
  sepayConnectionListSchema,
  sepayWebhookResponseSchema,
  sessionSchema,
  type AccountDataType,
  type SepayWebhookPayload,
} from "@tallylane/contracts";
import { SignJWT } from "jose";

const base = new URL(process.env.SEED_API_URL ?? "http://127.0.0.1:3000");
if (!["127.0.0.1", "localhost", "[::1]"].includes(base.hostname)) {
  throw new Error("seed:dev only runs against a loopback API");
}
const secret = process.env.SYNTHETIC_PROOF_SECRET;
if (!secret) throw new Error("Set SYNTHETIC_PROOF_SECRET to the local server's value");
const tokenFile = process.env.SEED_TOKEN_FILE ?? join(tmpdir(), "tallylane-dev-token");
const subject = "tallylane-dev-seed";
const connectionLabel = "Dev seed";

async function call(path: string | URL, init: RequestInit & { token?: string } = {}) {
  const headers = new Headers(init.headers);
  headers.set("Content-Type", "application/json");
  if (init.token) headers.set("Authorization", `Bearer ${init.token}`);
  for (;;) {
    const response = await fetch(new URL(path, base), { ...init, headers });
    if (response.status !== 429) return response;
    await Bun.sleep(Number(response.headers.get("retry-after") ?? 5) * 1_000);
  }
}

async function json(response: Response, what: string): Promise<unknown> {
  if (!response.ok) throw new Error(`${what} failed with HTTP ${response.status}`);
  return response.json();
}

async function signIn(intent: "sign_in" | "register") {
  const challenge = challengeResponseSchema.parse(
    await json(
      await call("/v1/auth/challenges", {
        method: "POST",
        body: JSON.stringify({ provider: "google", intent }),
      }),
      "challenge",
    ),
  );
  const proof = await new SignJWT({
    nonce: challenge.nonce,
    intent,
    email: "dev-seed@example.invalid",
  })
    .setProtectedHeader({ alg: "HS256" })
    .setIssuer("urn:tallylane:synthetic:google")
    .setAudience("tallylane-api:local")
    .setSubject(subject)
    .setIssuedAt()
    .setExpirationTime("5m")
    .sign(new TextEncoder().encode(secret));
  return call("/v1/auth/exchange", {
    method: "POST",
    body: JSON.stringify({ challengeId: challenge.challengeId, proof }),
  });
}

let exchange = await signIn("sign_in");
if (!exchange.ok) exchange = await signIn("register");
const token = sessionSchema.parse(await json(exchange, "sign in")).accessToken;

// The webhook key is shown only once, so rotate the seed connection to get a fresh one.
const { connections } = sepayConnectionListSchema.parse(
  await json(await call("/v1/me/sepay/connections", { token }), "list connections"),
);
const existing = connections.find((c) => c.label === connectionLabel && c.status === "active");
const credentials = sepayConnectionCredentialsSchema.parse(
  await json(
    await call(
      existing ? `/v1/me/sepay/connections/${existing.id}/rotate` : "/v1/me/sepay/connections",
      {
        method: "POST",
        token,
        body: JSON.stringify(existing ? {} : { label: connectionLabel }),
      },
    ),
    "connection",
  ),
);

// [day, gateway, account, direction, VND, content]
type Row = [number, string, string, "in" | "out", number, string];
const monthly: Row[] = [
  [1, "Vietcombank", "0011000000001", "in", 22_000_000, "LUONG THANG"],
  [1, "Vietcombank", "0011000000001", "out", 6_000_000, "TIEN NHA"],
  [3, "MBBank", "0900000002", "out", 2_000_000, "HOC PHI"],
  [5, "MBBank", "0900000002", "out", 350_000, "TIEN DIEN"],
  [6, "MBBank", "0900000002", "out", 150_000, "TIEN NUOC"],
  [7, "MBBank", "0900000002", "out", 220_000, "INTERNET"],
  [9, "Techcombank", "1900000003", "out", 185_000, "SIEU THI"],
  [11, "Techcombank", "1900000003", "out", 55_000, "CA PHE"],
  [13, "MBBank", "0900000002", "out", 120_000, "chuyen tien"],
  [15, "Vietcombank", "0011000000001", "out", 3_000_000, "CHUYEN TIET KIEM"],
  [17, "Techcombank", "1900000003", "out", 640_000, "SIEU THI"],
  [19, "MBBank", "0900000002", "out", 95_000, "AN TRUA"],
  [21, "Techcombank", "1900000003", "in", 250_000, "HOAN TIEN DON HANG"],
  [23, "MBBank", "0900000002", "out", 410_000, "XANG XE"],
  [26, "Techcombank", "1900000003", "out", 1_250_000, "MUA SAM"],
  [28, "MBBank", "0900000002", "out", 75_000, "PHI GUI XE"],
];

// Vietnam time, so early on the first of a month the seed already has that month.
const now = new Date(Date.now() + 7 * 60 * 60 * 1_000);
const payloads: SepayWebhookPayload[] = [];
for (let back = 5; back >= 0; back -= 1) {
  const month = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth() - back, 1));
  const stamp = month.toISOString().slice(0, 7);
  monthly.forEach(([day, gateway, accountNumber, transferType, amount, content], index) => {
    if (back === 0 && day > now.getUTCDate()) return;
    const id = Number(stamp.replace("-", "")) * 100 + index;
    // Everyday spending drifts by month so totals are not identical.
    const transferAmount = amount < 1_500_000 ? amount + ((back * 7 + index) % 5) * 5_000 : amount;
    payloads.push({
      id,
      gateway,
      accountNumber,
      transferType,
      transferAmount,
      content,
      description: content,
      transactionDate: `${stamp}-${String(day).padStart(2, "0")} ${String(8 + (index % 12)).padStart(2, "0")}:15:00`,
      referenceCode: `SEED${id}`,
    });
  });
}
// Same amount, time, and account without a reference: flagged for review, never merged.
for (const original of payloads.filter((p) => p.content === "SIEU THI").slice(-2)) {
  payloads.push({
    ...original,
    id: Number(original.id) + 50_000_000,
    referenceCode: null,
  });
}

const counts = { sent: 0, duplicate: 0, possible: 0 };
for (const payload of payloads) {
  const result = sepayWebhookResponseSchema.parse(
    await json(
      await call(credentials.webhookUrl, {
        method: "POST",
        headers: { Authorization: `Apikey ${credentials.apiKey}` },
        body: JSON.stringify(payload),
      }),
      "webhook",
    ),
  );
  counts.sent += 1;
  if (result.duplicate) counts.duplicate += 1;
  if (result.possible) counts.possible += 1;
}

const records: Record<AccountDataType, string[]> = {
  work: ["Theo dõi tiền thuê nhà", "Xem lại chi tiêu hằng tuần", "Bổ sung danh mục còn thiếu"],
  inbox: ["Một bản nháp cần bạn duyệt", "Kiểm tra khoản chi có thể trùng"],
  chat: ["Tháng này mình chi bao nhiêu?"],
  automation: ["Nhắc đóng tiền điện", "Nhắc đóng học phí"],
  memory: ["Lương về ngày 1 hằng tháng", "Tiền nhà đóng ngày 1"],
  artifact: ["Ghi chú chi tiêu tháng này"],
};
const current = accountDataRecordListSchema.parse(
  await json(await call("/v1/me/account-data", { token }), "list records"),
).records;
let created = 0;
for (const [kind, titles] of Object.entries(records)) {
  for (const title of titles) {
    if (current.some((r) => r.kind === kind && r.payload.title === title)) continue;
    await json(
      await call("/v1/me/account-data", {
        method: "POST",
        token,
        body: JSON.stringify({ kind, payload: { title, synthetic: true } }),
      }),
      "create record",
    );
    created += 1;
  }
}

await writeFile(tokenFile, token, { mode: 0o600 });
await chmod(tokenFile, 0o600);
console.log(JSON.stringify({ ...counts, recordsCreated: created, tokenFile }));
