# Managed services and free-tier assessment

Research date: 2026-12-08. The owner asked to prioritize evaluating Supabase
because of its free services, use Firebase Cloud Messaging (FCM) for
notifications, and minimize early-stage cost across suitable free offerings.
The owner subsequently authorized and created a Free Supabase sandbox, using a
database password entered privately. This does not approve uploading provider
credentials, connecting real accounts, enabling notifications, deploying a
service or sending financial data. The exact terms, quotas, regions and actual
project configuration must be rechecked before any commitment.

## Supabase: candidate, not yet cleared for identity

[V-doc] The public [pricing page](https://supabase.com/pricing) listed at
review time: two active free projects, 500 MB database size per project,
50,000 monthly active users, 1 GB file storage, 5 GB egress plus 5 GB cached
egress, 500,000 Edge Function invocations, 200 peak Realtime connections and
two million Realtime messages per month. Scope, metering, caps and current
prices are controlled by the provider; do not treat these as a forecast of
Tallylane's actual cost or simultaneous capacity. The provider's
[billing documentation](https://supabase.com/docs/guides/platform/billing-on-supabase)
describes organization-based billing and free-project limits.

[V-doc] The same pricing page says Free does not include automatic database
backups or point-in-time recovery. Its [production checklist](https://supabase.com/docs/guides/platform/going-into-prod)
says low-activity free projects may be paused after seven days and free-plan
database backups are not available to download. A paused project is an
availability problem, and an independent, tested backup strategy remains
necessary. Do not advertise guaranteed availability, recovery or zero cost.

[V-doc, U] Supabase Auth documents automatic linking based on matching email;
manual linking is beta. The owner's requirement is stricter: no automatic
merge, and the original sign-in method must approve linking/unlinking.
Upstream Auth has experimental provider-linking domains, but hosted support,
all bypass paths, unlink authorization, rollback and account recovery remain
unverified. Detailed provider acceptance criteria and source citations are in
[managed-identity-acceptance.md](managed-identity-acceptance.md). Do not enable
or ship Supabase Auth as the linking authority until those checks pass.

[I] Postgres, Auth, Edge Functions, Storage and Realtime may be evaluated for
separate responsibilities, not automatically adopted because they are free.
Any exposed table, function, storage object, subscription and service token
needs a server-side authorization design and negative tests. Supabase's
[RLS guidance](https://supabase.com/docs/guides/database/postgres/row-level-security)
notes that privileged keys can bypass row-level security; such keys must not
be embedded in a mobile app. RLS and provider-side encryption alone do not
prove the owner's requested client-side encryption or safe key recovery.

## Firebase Cloud Messaging on Apple devices

[V-doc] The [Firebase pricing page](https://firebase.google.com/pricing)
lists Cloud Messaging as no-cost at review time, while
[FCM quotas and throttling](https://firebase.google.com/docs/cloud-messaging/throttling-and-quotas)
still apply; HTTP 429, retry limits and downstream APNs constraints must be
handled. Other products used to create or dispatch messages can have separate
quotas or charges, and no delivery or cost guarantee follows.

[V-doc] The [Apple-platform FCM guide](https://firebase.google.com/docs/cloud-messaging/ios/client)
says FCM uses APNs for Apple-platform delivery and requires an APNs
authentication key configured in Firebase. Its guide also distinguishes
registration/notification handling, including explicit APNs-token mapping for
SwiftUI or when method swizzling is disabled. The provider's
[server-environment guide](https://firebase.google.com/docs/cloud-messaging/server-environment)
describes a trusted server as well as the FCM backend. An app must not embed a
server credential or APNs signing key. Key creation, upload, project setup,
permission prompts, remote sends and real-device tests all require separate
owner approval. No credentials or notification were created or sent here.

[V-doc] [FCM delivery reporting](https://firebase.google.com/docs/cloud-messaging/understand-delivery)
distinguishes a message enqueued or handed to APNs from a message actually
received on a device; its more detailed reported received metric is Android
specific. Do not claim that a successful send means an iPhone displayed a
notification, or that a push guarantees background execution.

[I] Prefer local notifications when the approved local-only workflow can
provide them; remote notifications require a separate purpose, authorization,
privacy and reliability design. Treat installation identifiers and push tokens
as sensitive identifiers. Push payloads should contain no financial amounts,
account details, raw transaction text, or memory content by default; keep
user-visible content and lock-screen exposure subject to explicit product and
privacy review. Do not enable Analytics, crash uploads, ad products or other
data collection merely because a free tier exists.

## Boundaries and next checks

1. Evaluate managed identity against the [acceptance contract](managed-identity-acceptance.md)
   using isolated synthetic identities in the authorized sandbox. Obtain
   separate approval for additional external identity-provider setup. If a provider
   cannot enforce origin approval or prevent unsafe auto-linking at the trusted
   boundary, it is not suitable for this requirement.
2. Separately specify account-bound encryption, trusted-device enrollment,
   user-held recovery key, rotation, key loss, deleted-data conflict handling,
   and restoration previews before storing any real financial data remotely.
   No custom cryptographic scheme or production-ready E2EE claim is adopted.
3. Verify quotas, optional-product billing, app-store entitlements, service
   account access, token lifecycle, notification settings, region, vendor
   retention and incident response before provisioning or launch.
4. Evaluate additional free platforms only for concrete requirements and
   compare privacy, security, availability, portability and total cost. Free
   tier alone is not a reason to add infrastructure or transmit sensitive data.

At the initial assessment, no service resource, provider account, push key,
schema, policy, project or financial payload had been created or changed.
The later Supabase sandbox creation and dashboard observations are recorded in
the acceptance contract. Context7 and the Cloudflare skill
were unavailable with connection-reset errors during this research; the
claims above were instead checked against the linked official pages. No
Cloudflare quota or configuration is asserted here.
