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

## Google consent screen (project `tallylane-dev`)

- Published to production on 2027-01-01, app name "Tallylane", home page and privacy links set.
- Owner decision: dev and production share this project until the app grows; split dev out later.
- After the web is back, confirm `/` and `/privacy` load, then press **Verify branding** on the Branding page (domain ownership in Search Console may be asked).
- The Drive and Calendar scopes are not verified: connector users would see the unverified-app screen, capped at 100 users. Nothing reads their content yet, so consider removing the scopes until something does.
- A sign-in with an account outside the old test list has not been tried.

## Before real users: privacy gaps

The rewritten `/privacy` notice states these as they are. Fix them, then update the notice.

- Account deletion (#116) is merged but has not run deployed: `CRON_SECRET` must be set, the new screen has not been tried with a real Google sign-in, and restoring a backup can bring deleted accounts back.
- No published privacy or support contact.
- Single bank transactions and raw SePay webhooks can only be deleted with the whole account.
- In-app privacy text in `Localizable.xcstrings` still says elsewhere that data stays on the device and needs the same check for Cloud AI, which the release server does not offer (#116 corrected only the deletion strings).
- `PrivacyInfo.xcprivacy` declares no collected data types.
- #112 stores Automations on the server; the notice says they last one session and must change with it.

## Open

- Complete a real Google sign-in through `bun run dev:admin`, then call `/v1/admin/service-status` with the token.
- No automated test covers how the staff page derives the `/api` prefix.
