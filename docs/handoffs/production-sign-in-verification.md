# Production sign-in: remaining verification

State on 2027-01-01, after PR #111. Staff sign in with the App's Google client and are authorized by `ADMIN_EMAILS`. Clients reach the API at `https://tallylane.resonance.io.vn/api`, which `apps/web/vercel.json` rewrites to `https://tallylane-api.vercel.app`.

## Done

- Local: a real Google sign-in on the staff page issued a session with every staff permission. Calling an admin endpoint with that token by hand is untested; API tests cover it with fixture tokens. That sign-in used a temporary launcher with the same settings; `bun run dev:admin` ([API README](../../apps/api/README.md#try-admin-sign-in-locally)) has only served the page so far.
- Google Cloud (Tallylane Dev, App web client): JavaScript origins `https://tallylane.resonance.io.vn` and `http://localhost:3000`.
- GitHub variable `TALLYLANE_API_BASE_URL` is the `/api` address.

## Blocked until 2027-01-15

The Vercel team is paused for exceeding fair use limits. Deployments return `402` and saving environment variables is refused.

## Next, in order

1. Add to `tallylane-api`, Production only: `GOOGLE_CLIENT_ID` and `GOOGLE_IOS_CLIENT_ID` (`GIDServerClientID` and `GIDClientID` in `apps/ios/Config/Info.plist`), `API_PUBLIC_URL=https://tallylane.resonance.io.vn/api`, and `ADMIN_EMAILS` (ask the owner; never commit it). `DATABASE_URL` already exists.
2. Redeploy Production from `main` for `tallylane-api` and `tallylane-web`.
3. Check `https://tallylane.resonance.io.vn/api/health` and `/api/ready`.
4. Sign in at `https://tallylane.resonance.io.vn/api/v1/admin/auth/google` and call `/api/v1/admin/service-status` with the token.
5. **Before launch, check rate limiting behind the rewrite.** The API counts requests by `x-vercel-forwarded-for`, and the API README notes that a proxy in front of Vercel becomes the counted address. The rewrite is such a proxy, so all users may share one limit of 30 requests a minute. From two networks, exhaust the limit on one and see whether the other still gets `200`. If it does not, choose between calling the API host directly and having the rewrite pass the client address in a way the API can trust.
6. Sign in from a TestFlight or device build against the `/api` address.

## Open

- Complete a real Google sign-in through `bun run dev:admin`, then call `/v1/admin/service-status` with the token.
- No automated test covers how the staff page derives the `/api` prefix.
