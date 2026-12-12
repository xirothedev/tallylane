# Managed identity acceptance contract

Date: 2026-12-08. The owner selected evaluation of a managed identity
service, subject to proving that it enforces the account-linking policy.
The owner later authorized creation and testing of a dedicated Supabase Free
sandbox with synthetic data. This does not approve production deployment,
real financial data or real identity-provider accounts. This document defines
**acceptance criteria**, not an implemented authentication mechanism, vendor
certification or security audit.

The owner subsequently prioritized evaluation of Supabase and selected FCM
as a notification direction while requesting economical use of free tiers.
This does not waive the identity gates or approve creating either project;
see [free-tier service assessment](free-tier-service-assessment.md).

## Non-negotiable outcomes

- An identity authenticated by Apple or Google is distinct from a Tallylane
  account and a separate iCloud or Drive storage grant. A candidate identity
  cannot gain access to an existing account because the email matches, or
  merely because the candidate identity authenticated successfully.
- A link stays pending until the account's original sign-in method proves
  control and the person explicitly approves that candidate. The original
  method must also authorize removal of another linked method. The origin and
  link state must survive sessions and devices without silently changing.
- An identity already bound to a different Tallylane account cannot be linked
  to this account until the explicitly authorized unlink or deletion process
  has finished. Never silently merge existing accounts or financial datasets.
- Authentication and authorization must be checked by the trusted service,
  not just the app. Client-controlled provider names, email addresses, boolean
  `confirmed` values, callback URLs and timestamps cannot establish proof.
  A managed provider's native identity-link API is not assumed to meet these
  requirements merely because it verifies a session.
- Financial records, Chat, memory, model prompts and encryption recovery keys
  must not be sent to an identity service merely to establish identity. The
  exact identity metadata, residency, retention, deletion, provider terms and
  privacy disclosures need separate review and minimization.

## Candidate gates

Each candidate requires current first-party documentation and a synthetic
test environment before being accepted:

1. **No hidden auto-link:** prove behavior for same-email Apple/Google users,
   different emails, Apple private relay, verified/unverified/absent emails,
   repeat sign-in and existing links. Include direct provider endpoints, SDK
   calls, admin paths and account migration. A UI switch alone is insufficient.
2. **Origin proof and consent:** validate a fresh, request-bound original
   provider proof on the server; ensure candidate proof and explicit approval
   refer to the same pending request. Prevent stale/replayed proofs and
   approvals, and reject wrong issuer, audience, subject, nonce or redirect.
   The actual proof mechanism and freshness policy must be specified and
   checked against the selected provider's current documentation.
3. **Collision and races:** enforce one binding per verified provider subject
   with durable, atomic server-side operations. Concurrent proposals,
   approval versus unlink, and retry after an uncertain result must not attach
   an identity to two accounts or fabricate a successful outcome.
4. **Unlink and recovery:** only the original provider can authorize unlinking
   another identity under the owner's current policy. Lost-origin recovery,
   account deletion, revoked provider credentials, and malicious or stale
   sessions need explicit independently reviewed procedures; no email-only
   recovery or automatic deletion on non-response.
5. **Managed-service hooks:** determine whether a blocked hook prevents or
   rolls back the identity mutation itself, not just issuance of a token.
   Verify hook coverage for auto-link, manual link, unlink, admin operations,
   token refresh and provider callbacks. Do not assume a before-sign-in hook
   establishes atomicity of a prior link.
6. **Operations and privacy:** test outages, timeout and retry semantics,
   rate limits, audit record minimization, account deletion, provider
   revocation, costs, region, access controls and vendor incident response.
   Capture only synthetic identifiers and no secrets in test artifacts.

## Current evidence and blockers

[V-doc] Firebase describes automatic linking in certain trusted-provider
same-email cases and documents a blocking hook triggered by identity linking.
Its reviewed documentation also describes a multiple-accounts-per-email
setting, but does not establish that it blocks every auto-link path or that a
denied hook rolls back the link mutation. Firebase's blocking-function guide
says the project must be upgraded to Firebase Authentication with Identity
Platform and describes a seven-second response deadline; pricing and the
resulting availability implications have not been evaluated. See [Firebase users](https://firebase.google.com/docs/auth/users)
and [blocking functions](https://firebase.google.com/docs/auth/extend-with-blocking-functions).

[V-doc] Supabase documents automatic email-based identity linking and beta
manual linking. [V-source] Upstream Auth code at commit `10ef10789d1e`
contains experimental provider-linking domains and a signed-in identity
deletion path. Hosted configuration, all middleware and API paths, support
policy and the owner's original-provider approval are not established by
source inspection. See the [identity guide](https://supabase.com/docs/guides/auth/identities),
[configuration source](https://github.com/supabase/auth/blob/10ef10789d1ee4fb422b448047e67e3e264c0482/internal/conf/configuration.go#L359-L405)
and [identity endpoint source](https://github.com/supabase/auth/blob/10ef10789d1ee4fb422b448047e67e3e264c0482/internal/api/identity.go#L18-L68).

Neither candidate has passed this contract. Do not rely on native
linking/unlinking as the product authorization layer or use real accounts
until the unresolved behavior and separate owner approval are obtained. Local
fakes can test Tallylane decision logic but cannot prove that a managed
provider enforces it.

## Supabase sandbox checkpoint (2026-12-08)

[V-dashboard] The owner authorized creation of organization `Tallylane` and
project `tallylane-dev` on Free in Singapore. During creation a free-project
limit warning appeared, but the project subsequently appeared in the
organization and dashboard. This is not a guarantee of continued availability
or cost. The default branch is labelled Production by the dashboard; the
project is for synthetic testing only. During creation, automatic API grants
for new tables were deselected and automatic RLS for new tables selected;
these form choices have not been independently tested against newly created
tables. The Data API is enabled. No application tables or policies were
created or tested.

[V-dashboard] On the Auth providers page, Apple and Google were disabled,
email was enabled, manual linking and anonymous sign-in were disabled, signup
and email confirmation were enabled. Before the synthetic test, the users page
reported no users. Auth Hooks showed no configured hooks; the Free-plan hook menu offered
Before User Created, custom token, email and SMS hooks but not the two
plan-restricted verification-attempt hooks. These observations are a
configuration snapshot, not negative endpoint tests and not proof that
automatic linking is disabled.

[V-source, U] In the upstream Auth source snapshot at commit
[`0c8e2523a25d`](https://github.com/supabase/auth/tree/0c8e2523a25d295cc56ad8dda3175bb0d131fcae),
the [external callback](https://github.com/supabase/auth/blob/0c8e2523a25d295cc56ad8dda3175bb0d131fcae/internal/api/external.go#L207-L256)
invokes a pre-create check before the callback transaction, and the
[pre-create hook helper](https://github.com/supabase/auth/blob/0c8e2523a25d295cc56ad8dda3175bb0d131fcae/internal/api/hooks.go#L52-L119)
returns without invoking the hook if the linking decision is not CreateAccount.
The callback's LinkAccount branch creates the identity for an existing user.
For native PKCE, that transaction precedes the later token exchange. Thus a
Before User Created hook alone is not evidence that auto-link mutation is
blocked, and blocking token issuance alone is not proof of rollback. This is
source inspection, not proof of the hosted sandbox's deployed version,
configuration or runtime behavior.

[V-dashboard] The dashboard's admin form created one synthetic email user,
`identity-probe@example.com`, with a randomly generated throwaway password;
the form stated that no confirmation email would be sent. A second admin-form
creation with the same email was rejected with "A user with this email address
has already been registered". The fake user is left in the sandbox. This is
one admin-create duplicate test, not a test of sign-up, OAuth, identity merging
or any original-provider approval. No real identity or financial data was used.

[U] No Apple/Google test providers or credentials were configured, and no
sign-in, automatic linking, manual linking, unlink,
collision, replay or hook rollback was exercised against the sandbox. Testing
the required Apple/Google behavior still needs isolated provider credentials
and synthetic identities, or a proven supported synthetic provider setup;
the owner must separately approve any additional external provider setup or
real-account use. Do not conclude Supabase meets the acceptance contract.

The owner subsequently authorized configuration of real Apple and Google
credentials for the development sandbox, without signing in or running tests,
and requested Vercel Labs emulation for CI. A manual-only workflow and
synthetic emulator smoke checks are prepared under
`Tools/IdentityEmulation/`; they do not exercise this acceptance contract.
Provider setup is in progress and must not be described as complete until the
dashboard settings have been verified. Real credentials must never be placed
in emulator fixtures, CI logs, source control, or test artifacts.

[V-dashboard] A separate Google Cloud project named `Tallylane Dev`, a
Google OAuth web client for the Supabase development callback and an iOS
OAuth client for the current app bundle identifier were created.
The user selected the support/contact email and accepted the displayed terms.
No login or linking test was performed. Billing configuration, client
credentials in Supabase and native iOS configuration require separate status
checks. A later providers-page snapshot showed Google enabled after the owner
completed the configuration. This verifies the dashboard state only, not the
credential values, login, the native client configuration or any account-linking
behavior. No claim is made that provider sign-in is ready. The web-client
creation dialog was closed without the assistant recording its secret.

[U] The owner stated that they no longer belong to their former developer
team and are not enrolled in the Apple Developer Program. Do not access or
modify the former team's Apple resources, assume the Xcode project's existing
team identifier belongs to the owner, create Apple credentials, or change
signing settings on that basis. Apple provider configuration and real-device
signing remain blocked pending an independently authorized team or enrollment.
The [Apple enrollment page](https://developer.apple.com/programs/enroll/)
listed USD 99 per membership year when reviewed; actual local pricing and
eligibility must be checked by the owner before any enrollment decision.

[V-local] A read-only inventory found no cached local Supabase Auth/GoTrue
container image at this checkpoint; the Supabase CLI was present. This is not
a service execution or provider test. No image was downloaded and no local
stack or cloud project was started.
