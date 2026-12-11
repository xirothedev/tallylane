# Apple PCC security/privacy evidence (research companion)

- **Date:** 2026-12-05
- **Purpose:** Address owner-requested PCC security/privacy research before treating deep research as complete. This is evidence collection, not a legal verdict and not approval of terms-only disclosure.
- **Constraint:** No real financial data; no simulator/build workloads; no product doc edits.
- **Related note:** `docs/research/on-device-ai-harness-design-20261205.md` (same worktree).

## Source access / validation status

| Source | URL | Status (2026-12-05) | Notes |
|---|---|---|---|
| Apple Security Engineering blog (PCC) | https://security.apple.com/blog/private-cloud-compute/ | Fetched and text-extracted | Primary Apple source; JS page but readable via HTML extraction. |
| Apple Platform Security Guide (PDF) | https://help.apple.com/pdf/security/en_US/apple-platform-security-guide.pdf | Downloaded (2.9MB, Last-Modified 2026-08-03 header) | Text extracted with pypdf; no 'Private Cloud Compute' string found by extraction (possible extraction limitation). Not used as PCC evidence beyond access note. |
| Apple Platform Security Guide PCC web anchor | https://support.apple.com/guide/security/private-cloud-compute-sec72c2abd3a/web | Redirected to welcome page on fetch | Anchor may have changed; PDF/web landing used instead. |
| Apple Intelligence & Privacy legal page | https://www.apple.com/legal/privacy/data/en/intelligence-engine/ | Fetched and text-extracted | Apple legal/privacy page; contains PCC data-handling statements. |
| App Store Review Guidelines | https://developer.apple.com/app-store/review/guidelines/ | Fetched (partial extract) | General privacy/data minimization rules; no PCC-specific developer clause found in extracted text. |
| App Privacy Details | https://developer.apple.com/app-store/app-privacy-details/ | Fetched (partial extract) | JS-heavy; limited extraction. Needs manual review for AI/PCC disclosure expectations. |
| Developer doc: Adding server-side intelligence with Private Cloud Compute | https://developer.apple.com/documentation/foundationmodels/adding-server-side-intelligence-with-private-cloud-compute | JS-rendered; confirmed via Apple docs JSON/Context7 excerpts | Developer-facing PCC API/availability/entitlement/network behavior. |
| Developer doc: Detecting available Apple Foundation Models | https://developer.apple.com/documentation/foundationmodels/detecting-available-apple-foundation-models | JS-rendered; confirmed via Context7 excerpt | Shows PCC availability states and entitlement caveat. |
| Developer doc: Privately processing user data in the cloud with Private Cloud Compute | https://developer.apple.com/documentation/foundationmodels/privately-processing-user-data-in-the-cloud-with-private-cloud-compute | JS-rendered; not fully extractable in this environment | URL exists; content requires browser/Apple docs UI. |
| Apple security PCC docs landing | https://security.apple.com/documentation/private-cloud-compute/ | JS-rendered shell extracted only | Could not extract substantive security text in this environment. |

## Verified Apple claims (with attribution)

### A. Apple Security Engineering blog — Private Cloud Compute (V-doc, Apple claim)
Source: https://security.apple.com/blog/private-cloud-compute/ (fetched 2026-12-05).

Apple states (selected claims relevant to Tallylane risk assessment):
- PCC is for requests needing larger models in cloud; designed for private AI processing. Apple claims it extends device security/privacy into cloud and that personal user data sent to PCC is not accessible to anyone other than the user — not even to Apple. (Apple claim; security architecture claim, not a legal verdict.)
- Core requirement: stateless computation on personal user data. Data used exclusively to fulfill user request; must not be retained, including via logging or for debugging, after response returned. "No trace" goal stated. (Apple claim.)
- Enforceable guarantee: no privileged runtime access that bypasses PCC privacy guarantees, even during outage/incident; no runtime mechanism to enlarge privileged access envelope (e.g., loading additional software). (Apple claim.)
- Non-targetability: attacker should not be able to target specific user's data without broad compromise likely to be detected. (Apple claim.)
- Verifiable transparency: security researchers must be able to verify guarantees and that running software matches public promises. (Apple claim; verification requires researcher access/process.)
- PCC does not use end-to-end encryption for request processing because model must access request data; instead Apple claims technical enforcement of privacy during processing and inability to retain user data after duty cycle. (Apple claim.)

**What this does not prove by itself:** independent verification by this project, absence of bugs/misconfiguration, regulatory sufficiency, or that third-party app requests have identical guarantees to first-party Apple Intelligence features beyond Apple's stated PCC architecture. [U]

### B. Apple Intelligence & Privacy legal page (V-doc, Apple claim)
Source: https://www.apple.com/legal/privacy/data/en/intelligence-engine/ (fetched 2026-12-05).

Apple states:
- For some tasks, Apple Intelligence may send request to Private Cloud Compute.
- PCC is a server-based intelligence system designed to handle more complex requests while protecting your privacy.
- "The data being processed in Private Cloud Compute is not stored or made accessible to Apple."
- "It is processed only to fulfill your request, after which point the results are returned securely to your device and are not retained by Private Cloud Compute."
- When request is processed on PCC or using Private Information Retrieval, Apple may collect limited information about the request, such as approximate size of request and response, which features are used for the request, and how long the request takes to complete. (Metadata claim; not request content.)
- Users can turn on Apple Intelligence & PCC transparency logging report in Settings/Privacy & Security to see requests sent off device and processed by PCC.

**Caveat:** this page is framed around Apple Intelligence user features; it does not explicitly enumerate third-party developer Foundation Models PCC requests. Applicability to third-party app data is plausible but must not be asserted as explicitly documented without a source that says so. [U]

### C. Foundation Models developer docs (V-doc)
Sources: https://developer.apple.com/documentation/foundationmodels/adding-server-side-intelligence-with-private-cloud-compute ; https://developer.apple.com/documentation/foundationmodels/detecting-available-apple-foundation-models ; https://developer.apple.com/documentation/foundationmodels/origami-crafting-a-dynamic-tutorial-for-apple-intelligence (retrieved 2026-12-05 via Context7 excerpts/Apple docs). 

Verified developer-facing facts:
- `PrivateCloudComputeLanguageModel` is separate from `SystemLanguageModel` (cloud/server-based path, not on-device).
- PCC requires network connection and Apple Intelligence support; Apple guidance: if request fails because network unavailable, retry using on-device model.
- Availability must be checked (`.available`, `.unavailable(.deviceNotEligible)`, `.unavailable(.systemNotReady)`, unknown).
- PCC use requires managed PCC entitlement in build (per docs/sample). Docs note: `.available` may be returned even without PCC entitlement, but app crashes on first prompt without it (doc/sample note).
- Developer can choose `SystemLanguageModel` (default/on-device) or `PrivateCloudComputeLanguageModel`.

**Not found in accessible extracts:** explicit statement that third-party app prompts/outputs are/are not used for model training, exact retention windows beyond "not retained" claims, who at Apple (if anyone) can access under exceptional cases, or explicit App Review text for PCC/Foundation Models data disclosure. [U]

## Assessment for Tallylane (research, not decision)

| Question | Evidence status |
|---|---|
| Encryption in transit | Not explicitly detailed in extracted sources; PCC requires network and Apple claims secure return to device. Treat as unproven detail beyond Apple's claims; consult full PCC security docs/guide. [U] |
| Attestation/verifiable transparency | Apple blog claims verifiable transparency and researcher verification. [V-doc Apple claim] |
| Data retention/logging | Apple privacy page: not stored/made accessible to Apple, processed only to fulfill request, not retained by PCC; limited metadata (size/features/duration) may be collected. Blog: not retained including logging/debugging. [V-doc Apple claim] |
| Training use | No explicit 'not used to train' statement found in extracted pages for PCC/Foundation Models developer API. Cannot assert either way. [U] |
| Who can access | Apple claims not accessible to anyone other than user, not even Apple; no privileged runtime access. This is an Apple claim requiring independent trust/verification. [V-doc Apple claim] |
| Third-party app obligations | Developer must handle entitlement, availability, network failure, fallback; general App Store privacy/data minimization rules apply. PCC-specific App Review/privacy-label obligations not fully extracted. [Partial] |
| Entitlements | Managed PCC entitlement required for PCC model use (developer docs/sample). [V-doc] |
| Availability/data flow | Requires Apple Intelligence-capable device/support, entitlement, network; cloud path (not on-device). [V-doc] |
| User controls/disclosure | Transparency report exists in OS settings (Apple privacy page). Owner-proposed terms-only/no-in-app-prompt is conditional and NOT approved; regulatory/consent requirements remain open. [U] |

## Regulatory/consent caveats (not legal advice)

- Apple claims strong privacy properties, but Tallylane must still make its own disclosures/consent choices under applicable law, App Store requirements, and user expectations. Do not treat Apple marketing/security claims as a legal compliance determination.
- Financial data may be sensitive in some jurisdictions; automatic cloud processing without explicit in-app consent may be unacceptable regardless of PCC claims. Owner proposal is conditional only.
- Data minimization: even if PCC is used, send only minimum necessary fields; prefer on-device AFM; do not send raw ledger/history unless required.

## What remains unproven / next evidence to collect

- Full content of https://developer.apple.com/documentation/foundationmodels/privately-processing-user-data-in-the-cloud-with-private-cloud-compute (JS-rendered).
- Full security.apple.com PCC documentation content (JS-rendered).
- Whether PCC/Foundation Models API requests from third-party apps are explicitly covered by the same 'not retained/not accessible/not used for training' language as Apple Intelligence features.
- App Privacy Details / App Review obligations specific to Apple Intelligence/PCC/Foundation Models.
- Independent researcher verification status and any limitations.
- Exact metadata collected for third-party PCC requests and retention period.

## Corrections to preliminary report (companion to main note)

- Main note previously said 'Store corrections as local structured feedback...' and 'Never use correction data to justify cloud transmission' — this conflicted with PCC-allowed policy update. Corrected in main note: correction data stays local by default; any PCC transmission only under same gate/policy/consent decisions and marked open.
- Main note previously mixed 'ephemeral by default' with 'keep original only by explicit user choice' for screenshots. Corrected to follow product rule: after review ask user to keep original locally or delete; no silent retention default beyond explicit choice/temporary processing needs; mark policy details open.
- Main note now explicitly marks PCC consent/disclosure as conditional proposal, not approved.