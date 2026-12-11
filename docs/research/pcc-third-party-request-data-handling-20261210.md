# Third-party Foundation Models requests to Private Cloud Compute: documented data handling

**Date:** 2026-12-10
**Scope:** What Apple officially documents about data handling when an app sends content to Private Cloud Compute (PCC) through the Foundation Models framework (`PrivateCloudComputeLanguageModel`, iOS 27): retention, logging, request metadata, training on user data, whether third-party-app handling is documented separately, entitlement and availability, disclosure duties, and what the no-retention claim does and does not address (server transfer, cross-border processing, financial data).
**Method:** Read the Tallylane guidance in `AGENTS.md`, `COMPLIANCE.md`, `docs/research/references.md` and `docs/research/iphone12-pcc-eligibility.md` first. Apple primary sources were then fetched directly on 2026-12-10: the security.apple.com PCC blog posts, the apple.com Apple Intelligence privacy page and Privacy Policy, the Private Cloud Compute Security Guide (security.apple.com DocC pages), developer.apple.com DocC pages for Foundation Models and the PCC entitlement, the PCC developer page, the App Store Review Guidelines, the App privacy details page, the Apple Intelligence requirements page, and the WWDC26 session transcripts for sessions 241 and 319. Quotations below are copied from the fetched text. In quotations, `[name]` denotes a code symbol from the source, `[descriptive text]` is my clarification, and `...` marks an omission.
**Constraints observed:** Documentation review only. No PCC request, entitlement request, app build, device test, SDK inspection or legal review was performed. No file other than this note was modified. This note records what Apple states; it does not give legal conclusions.

## Evidence and classification labels

The project's tags are preserved and scoped as in [docs/research/references.md](references.md):

| Tag | Meaning in this note |
| --- | --- |
| `[V-doc]` | Claim read in an Apple primary document or web page fetched for this note (developer, security, privacy, support or App Review documentation). Documentation evidence, not runtime evidence. |
| `[V-wwdc]` | Claim stated in an Apple-published WWDC26 session transcript. The transcript is Apple's, but it is caption-derived text, so punctuation and wording are approximate. |
| `[S]` | Secondary source. No external secondary source is relied on in this note. |
| `[I]` | Inference drawn from the cited facts; not directly stated by Apple. |
| `[H]` | Hypothesis or starting-point design idea, to be tested. |
| `[U]` | Unverified, unknown, or not established by the reviewed evidence. |

**Limits of vendor statements:** every claim attributed to Apple below is an Apple claim tagged as documented evidence. Apple's PCC transparency programme (published binaries, transparency log, research environment, bounty) is Apple's own programme; I did not reproduce its verification or review any independent audit report. `[V-doc]` means "Apple documents this", never "this is independently audited".

## Summary

- **PCC request content is documented as non-retained.** Apple says PCC processes request data only to serve the request and does not retain it afterwards, including in logs or for debugging; Apple's Security Guide ties this to the end of the device session. `[V-doc]` [1] [2] [5] [6]
- **Metadata is treated separately and is not nothing.** Apple's privacy notice says it may collect limited request metadata (approximate size, features used, duration), excludes request/response content, and says it is not linked to the Apple Account. Routing metadata is visible outside the PCC trust boundary by design. `[V-doc]` [1] [2] [9]
- **Training is addressed elsewhere, not in the PCC documents.** The only direct statement found is in Apple's general Privacy Policy: "Your private personal data is not used to train our foundational AI models." `[V-doc]` [11] The PCC blog, privacy page and Security Guide do not state a PCC-specific training policy `[U]`.
- **Third-party app use is documented as a PCC path, not with a separate retention policy.** Foundation Models docs and WWDC26 sessions describe `PrivateCloudComputeLanguageModel` and make brief privacy claims; no third-party-specific data-handling statement was found. `[V-doc]` `[V-wwdc]` [3] [4] [12] [13]
- **No-retention is not no-transfer.** PCC is server-side (network required), and Apple now documents PCC workloads on Google Cloud as well as Apple data centres. Apple does not claim PCC processing stays in the user's country, and it says nothing PCC-specific about financial data or cross-border transfer; those remain developer/legal questions `[U]`. `[V-doc]` [9] [11] [12] [20]

## 1. Exactly what Apple states about retention, logging, metadata and training

For this note, **request content** means the prompt, attached documents, images and the model's returned result. **Metadata** means routing, authorization, accounting and telemetry fields that describe a request without carrying its content.

### 1.1 Request content and retention

| Apple's statement (exact) | Source | Tag |
| --- | --- | --- |
| "User data stays on the PCC nodes that are processing the request only until the response is returned. PCC deletes the user's data after fulfilling the request, and no user data is retained in any form after the response is returned." | PCC security blog [1] | `[V-doc]` |
| Core requirement: "This data must not be retained, including via logging or for debugging, after the response is returned to the user." Apple's framing: "a strong form of stateless data processing where personal data leaves no trace in the PCC system." | PCC security blog [1] | `[V-doc]` |
| "The data being processed in Private Cloud Compute is not stored or made accessible to Apple. It is processed only to fulfill your request, after which point the results are returned securely to your device and are not retained by Private Cloud Compute." | Apple Intelligence & Privacy [2] | `[V-doc]` |
| "Private Cloud Compute must only use the personal user data it receives to fulfill the user's request. User data must never be available to anyone other than the user, not even to Apple staff, not even during active processing. And once the session with the user's device terminates, PCC must not retain access to that data, in logs, for debugging, or in any other form." | PCC Security Guide, core requirements [5] | `[V-doc]` |
| "Private Cloud Compute must use it only to fulfill the user's request, and must not retain access to it once it completes the request." The design leaves "no accessible state behind in storage or in memory once processing completes." | PCC Security Guide, stateless computation [6] | `[V-doc]` |
| "No prompts are ever stored, and we make it possible for independent researchers to verify these claims." | WWDC26 session 241 [3] | `[V-wwdc]` |
| "Private Cloud Compute is designed with end-to-end privacy in mind, ensuring that user data is never stored. The data is only used for requests. And all of this has been independently verified by researchers." | WWDC26 session 319 [4] | `[V-wwdc]` |

**Multi-turn nuance.** PCC keeps encrypted conversation state so a long interaction does not have to be recomputed, but Apple says the decryption key does not stay with the node:

> "When PCC caches state, such as during a [multi-turn interaction], it caches that state encrypted with a key the user's device provides. PCC does not retain a copy of that key between turns." [5] `[V-doc]`

The Google Cloud implementation page adds that the node's cache store "drops entries when their time-to-live expires and evicts the oldest writes when it runs short of capacity", and that for a request arriving without a turn key the cache is encrypted "under a key derived from that request's own Data Encryption Key, which is reclaimed with the request". [21] `[V-doc]` Apple does not publish the TTL values in these pages `[U]`.

### 1.2 Logging

Apple does not state that PCC nodes emit no telemetry at all. It states that no *general-purpose* logging exists, that logs which can leave the node are pre-approved and audited, and that log persistence is off:

- "the system doesn't even include a general-purpose logging mechanism. Instead, only pre-specified, structured, and audited logs and metrics can leave the node, and multiple independent layers of review help prevent user data from accidentally being exposed through these mechanisms." [1] `[V-doc]`
- "The customer security policy requires log persistence to be off, so a node also keeps its log data in memory only until [splunkloggingd] either forwards a line or drops it." [7] `[V-doc]`
- "A specialist team audits each change to the metrics, log lines, and traces in those rules before deployment." The allow list is part of the measured software, and log export is filtered line by line. [7] `[V-doc]`
- Crash reports are partially or fully redacted, and partially redacted reports are rate-limited ("A maximum of three partially redacted logs is reported from each node per hour. Partially redacted reports are emitted randomly for 20 percent of crashes up to this limit."). Panic logs get no PCC-specific redaction but go through the shared DumpPanic interface. [7] `[V-doc]`
- Security events are exported as fixed schemas to Apple's event-collection service, where Apple security teams "analyze the data in aggregate to identify indicators of compromise". Apple says request-derived text is kept out of recorded fields such as process arguments and resolved hostnames. [7] `[V-doc]`
- "a node keeps no log that survives a reboot" [6] `[V-doc]`

The user-facing **Apple Intelligence Report** is a separate transparency feature, not a server log: after enabling it in Settings, a user can export the attestation bundles and request metadata for PCC requests (see 1.3). [2] [10] `[V-doc]`

### 1.3 Metadata, separated from request content

| Apple's statement (exact) | Source | Tag |
| --- | --- | --- |
| "Target diffusion starts with the request metadata, which leaves out any personally identifiable information about the source device or user, and includes only limited contextual data about the request that's required to enable routing to the appropriate model. This metadata is the only part of the user's request that is available to load balancers and other data center components running outside of the PCC trust boundary." | PCC security blog [1] | `[V-doc]` |
| "The metadata also includes a single-use credential, based on RSA Blind Signatures, to authorize valid requests without tying them to a specific user." PCC requests "go through an OHTTP relay — operated by a third party — which hides the device's source IP address". | PCC security blog [1] | `[V-doc]` |
| "Apple may collect limited information about the request, such as the approximate size of the request and response, which features are used for the request, and how long the request takes to complete. This data does not include any information about the content of your request or the returned result. It is not identifiable or linked to your Apple Account or other data Apple may have from your use of other Apple services." | Apple Intelligence & Privacy [2] | `[V-doc]` |
| "A request's routing metadata is the only portion readable outside the trust boundary. It carries only the context PCC needs to direct the request to the right model, and nothing that identifies the source device or user." | PCC Security Guide, non-targetability [8] | `[V-doc]` |
| Cost token "carries only the cost information, token issuer metadata, and bucketed timestamps. It does not include the raw model details or other per-request data used to compute the cost." | PCC Security Guide, request flow [9] | `[V-doc]` |
| The exported Apple Intelligence Report contains a `privateCloudComputeRequests` entry: `pipelineKind` ("Identifies the pipeline that served the request"), `pipelineParameters` ("Additional request parameters visible to the [routing layer] for routing decisions, such as the model or adapter"), `attestations`, and `outboundCalls` entries (target tool server, tool name, arguments) when tools were invoked. | PCC Security Guide, appendix [10] | `[V-doc]` |
| "Requests are counted with your user's iCloud account." | WWDC26 session 319 [4] | `[V-wwdc]` |
| One-time tokens are "cryptographically unlinkable" to the token request: "Because the OTT Redemption is cryptographically unlinkable to the OTT Request that the client sends during authentication, the user's identity can't be unmasked during inference". | PCC Security Guide, request flow [9] | `[V-doc]` |

**What these statements show:** Apple distinguishes request content from metadata. Metadata can be collected (privacy page), can exist outside the trust boundary for routing (security blog, Security Guide), and can be exported to the user (Apple Intelligence Report). Apple says it does not contain content, PII or account linkage. **What is not stated:** how long the collected request metadata is retained or where it is stored. That is `[U]` from the reviewed sources. The iCloud-account quota statement [4] and the "not linked to your Apple Account" statement [2] describe different purposes (usage accounting vs. request metadata); Apple's design uses unlinkable blind-signature tokens [9], but I did not independently assess the linkage properties `[U]`.

### 1.4 Training on user data

- The only direct statement found is in Apple's general Privacy Policy: "Your private personal data is not used to train our foundational AI models." It appears in a paragraph about Applebot and public web crawling, but the sentence itself is general. [11] `[V-doc]`
- The privacy page separately describes opt-in Device Analytics: "If you have chosen to opt in to share Device Analytics with Apple, Apple may use privacy-preserving techniques to collect data about aggregated trends, including about the content processed by Apple Intelligence, in order to improve Apple Intelligence. As a result of these protections, Apple can use this data to understand how to improve Apple Intelligence features without collecting individual user data or content." [2] `[V-doc]`
- None of the PCC documents reviewed (security blog, Security Guide, Foundation Models docs, developer PCC page, WWDC26 sessions 241/319) states a PCC-specific training or model-improvement policy. Whether the aggregated Device Analytics described in [2] is used for training is not stated; Apple says only "to improve Apple Intelligence". `[U]`

## 2. Is PCC handling for third-party apps documented separately?

**Finding: no separate third-party-app retention or data-handling policy was found in the reviewed sources.** Third-party access is documented as a new *entry point* to the same PCC system, with brief privacy claims rather than a distinct policy.

What Apple documents for the Foundation Models path:

- The developer article describes the server-based model as providing "a larger 32K-token context size and stronger reasoning", and a comparison table marks `PrivateCloudComputeLanguageModel` as "Preserves privacy ✅" (the on-device `SystemLanguageModel` also has ✅; PCC is marked 🚫 for "Works offline" and has a daily usage limit). It says "Using PCC requires a network connection" and "PCC is only available on devices that support Apple Intelligence". [12] `[V-doc]`
- The API reference abstract: "A variant of Apple Foundation Models that runs on Private Cloud Compute to provide enhanced capabilities while maintaining privacy guarantees." Its overview adds nothing about retention, logging or training. [13] `[V-doc]`
- WWDC26 session 241 states "No prompts are ever stored" in its PCC introduction and advises considering "privacy boundaries" when choosing models. [3] `[V-wwdc]`
- WWDC26 session 319 states user data "is never stored" and is "only used for requests", and notes that PCC requires an internet connection and is limited to Apple Intelligence devices. [4] `[V-wwdc]`
- The entitlement documentation is only: "A Boolean value that indicates whether the app can use Private Cloud Compute", pointing to the PCC developer page for eligibility. [14] `[V-doc]`

**Scope caveat.** The detailed retention, logging and metadata statements in [1], [2], [5]-[10] are written about PCC and "Apple Intelligence" in general; they do not name third-party apps or `PrivateCloudComputeLanguageModel`. The privacy page says "your request" in the context of Apple Intelligence features. Whether every statement applies verbatim to third-party app requests, and whether third-party requests appear in the Apple Intelligence Report, is not separately documented. `[U]`

Apple's App privacy guidance notes that the developer remains responsible for its own disclosures and is "not responsible for disclosing data collected by Apple", which is relevant to how PCC data would be labelled, but its application to PCC request content is a judgement for the developer/App Review, not something Apple states for PCC. [16] `[V-doc]` `[U]` applicability.

## 3. Entitlement and availability requirements

| Requirement | Apple's documented statement | Source | Tag |
| --- | --- | --- | --- |
| Managed entitlement | The app needs the `com.apple.developer.private-cloud-compute` Boolean entitlement, assigned to the account. | [14] [15] | `[V-doc]` |
| Developer eligibility | "Are enrolled in the App Store Small Business Program." "Have fewer than 2 million first-time app downloads from any of their apps on the App Store." "Have the Private Cloud Compute entitlement assigned to their account." | [15] | `[V-doc]` |
| Distribution | "Where Apple Intelligence is available, eligible developers can use PCC in their apps distributed on the App Store, and test PCC features via TestFlight or ad hoc distribution." | [15] | `[V-doc]` |
| Device eligibility | "PCC is only available on devices that support Apple Intelligence". Availability depends on "whether the device and region supports Apple Intelligence". | [12] | `[V-doc]` |
| OS | `PrivateCloudComputeLanguageModel` is available on iOS 27, macOS 27, watchOS 27 and visionOS 27 or later. | [12] | `[V-doc]` |
| Usage limits | Each person "gets a daily request limit"; iCloud+ can increase it. Requests are counted with the user's iCloud account. | [12] [15] [4] | `[V-doc]` `[V-wwdc]` |
| Network | PCC requires an internet connection. | [12] [4] | `[V-doc]` `[V-wwdc]` |
| Region/language | Apple Intelligence is available in supported languages and regions. Apple says: "Apple Intelligence features will not work for supported devices purchased in China mainland. For supported devices purchased outside of China mainland, Apple Intelligence features will not work if you are in China mainland and if your Apple Account Country or Region is also in China mainland." | [18] | `[V-doc]` |

**Device requirement in detail.** Apple's current requirements page says:

> "Apple Intelligence in iOS 27, iPadOS 27, macOS 27, watchOS 27, and visionOS 27 is available on iPhone Duo, iPhone 16 models or later, iPhone 15 Pro, iPhone 15 Pro Max, iPhone Air, iPad mini (A17 Pro and A20 Pro), iPad models with M1 or later, MacBook Neo (A18 Pro), Mac with M1 or later, Apple Vision Pro, Apple Watch Series 9 or later, Apple Watch Ultra 2 or later, and Apple Watch SE 3 when paired with an Apple Intelligence-enabled iPhone; some features require iPhone nearby." [18] `[V-doc]`

## 4. What an app must disclose, and what stays the developer's responsibility

These are Apple's App Review/privacy rules. They are quoted, not interpreted as legal advice.

**App Store Review Guidelines, section 5.1 (preamble):** "Protecting user privacy is paramount in the Apple ecosystem, and you should use care when handling personal data to ensure you've complied with privacy best practices, applicable laws, and the terms of the Apple Developer Program License Agreement, not to mention customer expectations." [17] `[V-doc]`

**5.1.1(i) Privacy Policies:** all apps "must include a link to their privacy policy in the App Store Connect metadata field and within the app in an easily accessible manner. The privacy policy must clearly and explicitly:" [17] `[V-doc]`

- "Identify what data, if any, the app/service collects, how it collects that data, and all uses of that data."
- "Confirm that any third party with whom an app shares user data ... will provide the same or equal protection of user data as stated in the app's privacy policy and required by these Guidelines."
- "Explain its data retention/deletion policies and describe how a user can revoke consent and/or request deletion of the user's data."

**5.1.1(ii) Permission:** "Apps that collect user or usage data must secure user consent for the collection ... Apps must also provide the customer with an easily accessible and understandable way to withdraw consent." [17] `[V-doc]`

**5.1.2(i) Data Use and Sharing:** "Unless otherwise permitted by law, you may not use, transmit, or share someone's personal data without first obtaining their permission. You must provide access to information about how and where the data will be used. You must clearly disclose where personal data will be shared with third parties, including with third-party AI, and obtain explicit permission before doing so." [17] `[V-doc]`

**5.1.1(ix) Regulated fields:** "Apps that provide services in highly regulated fields (such as banking and financial services, healthcare, gambling, legal cannabis use, air travel and crypto exchanges) or that require sensitive user information should be submitted by a legal entity that provides the services, and not by an individual developer." [17] `[V-doc]`

**Privacy label (App privacy details):** Apple requires the developer to provide privacy-practice information in App Store Connect for new apps and updates. Apple defines "collect" as:

> "'Collect' refers to transmitting data off the device in a way that allows you and/or your third-party partners to access it for a period longer than what is necessary to service the transmitted request in real time." [16] `[V-doc]`

Its worked example: if data "is sent to your servers then immediately discarded after servicing the request, you do not need to disclose this in your answers in App Store Connect." [16] `[V-doc]` Relevant data-type categories include "Other Financial Info" ("Such as salary, income, assets, debts, or any other financial information"), "Sensitive Info" (defined by Apple as racial/ethnic data, sexual orientation, pregnancy, disability, religion, union membership, political opinion, genetic information or biometric data), and "Other User Content". [16] `[V-doc]`

**What remains the developer's responsibility, per Apple's documents:**

- Complying with "privacy best practices, applicable laws, and the terms of the Apple Developer Program License Agreement" [17];
- Its own privacy policy and consent/withdrawal flows [17];
- Disclosing third-party sharing, "including with third-party AI", and obtaining explicit permission [17];
- Its privacy-label answers, including for third-party partners whose code it integrates [16].

Apple's Privacy Policy is Apple's own notice for Apple's processing; it does not transfer the developer's obligations to Apple. [11] Apple's end-user Apple Intelligence Usage Terms also say features may vary by region and that a user who chooses to use them does so "at your own initiative and are responsible for compliance with any applicable laws". [19] `[V-doc]`

## 5. Does no-retention address transfer to servers, cross-border transfer or sensitive financial data?

### 5.1 Transfer to servers

No. No-retention is a statement about what happens after a request reaches PCC; it is not a statement that data stays on the device. Apple documents that PCC is server-side, requires a network connection, and encrypts requests from the device to attested PCC nodes. [1] [12] [4] `[V-doc]` `[V-wwdc]`

- Requests are encrypted to the PCC nodes; load balancers and other components outside the trust boundary see only routing metadata and cannot decrypt the request. [1] `[V-doc]`
- The source IP is hidden from PCC infrastructure by a third-party OHTTP relay; the local relay instance "observes the device's rough geographical region, which is what enables routing to a nearby data center". [1] [9] `[V-doc]`
- Since June 2026, Apple says PCC workloads also run on Google Cloud with NVIDIA GPUs, "extending our industry-leading PCC privacy commitments to third-party data centers for the first time". Apple says the core requirements "remain exactly the same: stateless computation, enforceable guarantees, no privileged runtime access, non-targetability, and verifiable transparency", and that "PCC on Google Cloud will be gradually ramping towards the complete set of protections throughout the summer preview period." [20] `[V-doc]`
- Apple's Security Guide: "The flow is the same whether an Apple silicon node or a Google Cloud node serves the request." [9] `[V-doc]`

### 5.2 Cross-border transfer

Apple does not state in the reviewed PCC sources where a given PCC request is processed or that it stays in the user's country. What exists is:

- Apple's general Privacy Policy: "your personal data may be transferred to or accessed by entities around the world, including Apple-affiliated companies ... Apple complies with laws on the transfer of personal data between countries to help ensure your data is protected, wherever it may be." It also says personal data "is generally stored by Apple Inc. in the United States"; EEA/UK/Switzerland data is controlled by Apple Distribution International Limited in Ireland and transfers are governed by Standard Contractual Clauses; China data may be processed outside China. [11] `[V-doc]`
- PCC-specific: the relay sees a rough region to route to a nearby data centre [9], and PCC can run on Google Cloud [20]. No PCC data-residency guarantee was found. `[U]`

Whether a specific request constitutes a cross-border transfer, and what legal basis or safeguards apply, is not answered by Apple's no-retention statements and is not concluded here.

### 5.3 Sensitive financial data

Apple's reviewed PCC statements do not single out financial data, and no Apple document says PCC is approved for financial data or that no-retention satisfies financial-sector obligations. `[U]`

What is documented: App Review's 5.1.1(ix) applies to "highly regulated fields (such as banking and financial services ...)" and expects a legal-entity developer [17]; the privacy label has "Other Financial Info" and "Sensitive Info" categories [16]. Tallylane's own boundary is that PCC is a planned cloud path subject to review gates ([COMPLIANCE.md](../../COMPLIANCE.md)); that is a project requirement, not evidence of legal sufficiency.

### 5.4 What Apple claims and does not claim

| Apple documents | Apple does not state (in the reviewed sources) |
| --- | --- |
| Request content used only for the request and not retained after it; encrypted multi-turn caches with device-held turn keys. [1] [2] [5] [6] | That no data is transferred off the device. PCC is explicitly server-side and needs a network. [12] |
| Audited, allow-listed logging with persistence off; redacted crash reports. [1] [6] [7] | That zero operational or security telemetry leaves PCC nodes. Metrics and fixed-schema security events are documented. [7] |
| Limited request metadata that excludes content and is not linked to the Apple Account. [2] | A retention period or storage location for that metadata. `[U]` |
| PCC hosted on Apple silicon and Google Cloud, with the same stated core requirements. [20] | Data residency or that processing stays in the user's country. `[U]` |
| The developer must disclose and get permission for third-party AI sharing and remains responsible for its own privacy compliance. [17] | That no-retention resolves financial-data, cross-border or other legal obligations. `[U]` |

## 6. iPhone 12 Pro Max limitation (confirmation)

The existing note [22] concludes that iPhone 12 Pro Max is not eligible for the direct PCC path. The current primary sources agree at the documentation level:

- Apple's Apple Intelligence device list (quoted in section 3) does not include iPhone 12 Pro Max. [18] `[V-doc]`
- Foundation Models documentation says PCC "is only available on devices that support Apple Intelligence" and that availability depends on device and region. [12] `[V-doc]`
- The entitlement is additionally required for the app. [14] [15] `[V-doc]`

This is a documentation conclusion (`[V-doc]`), not a device availability check. No PCC call was attempted from any device for this note.

## Unverified items `[U]`

- Whether every retention, logging and metadata statement written for PCC/Apple Intelligence applies verbatim to requests made by third-party apps through `PrivateCloudComputeLanguageModel`, including whether those requests appear in the Apple Intelligence Report.
- The retention period, storage location and access controls for the limited request metadata Apple says it may collect.
- Whether Apple's no-retention and no-content-logging claims hold in production; no independent audit report or PCC request was reviewed.
- Whether opt-in aggregated Device Analytics data described by Apple is used for model training; Apple says only "to improve Apple Intelligence".
- PCC data-centre locations and data residency for a given user, and the current completion status of the Google Cloud PCC protections after the "summer preview period".
- How App Review will apply the privacy-label definition of "collect" to PCC request content, and whether a PCC call must be declared as sharing with third-party AI under 5.1.2(i).
- The legal classification of PCC processing as a cross-border transfer, and the legal treatment of sensitive financial data sent to PCC; these require counsel and were not concluded here.
- Tallylane's PCC entitlement approval, actual device availability, and behavior on iPhone 12 Pro Max (documented as ineligible).

## Sources

1. Apple Security, "Private Cloud Compute: A new frontier for AI privacy in the cloud", 2024-06-10 (current version fetched 2026-12-10). https://security.apple.com/blog/private-cloud-compute/
2. Apple, "Apple Intelligence & Privacy", page dated 2026-09-14 (fetched 2026-12-10). https://www.apple.com/legal/privacy/data/en/intelligence-engine/
3. Apple Developer, WWDC26 session 241, "What's new in the Foundation Models framework" (transcript fetched 2026-12-10). https://developer.apple.com/videos/play/wwdc2026/241/
4. Apple Developer, WWDC26 session 319, "Build with the new Apple Foundation Model on Private Cloud Compute" (transcript fetched 2026-12-10). https://developer.apple.com/videos/play/wwdc2026/319/
5. Apple Security, "Private Cloud Compute Security Guide: Core Security and Privacy Requirements" (fetched 2026-12-10). https://security.apple.com/documentation/private-cloud-compute/corerequirements
6. Apple Security, "Private Cloud Compute Security Guide: Stateless Computation" (fetched 2026-12-10). https://security.apple.com/documentation/private-cloud-compute/statelesscomputation
7. Apple Security, "Private Cloud Compute Security Guide: Management and Observability" (fetched 2026-12-10). https://security.apple.com/documentation/private-cloud-compute/management
8. Apple Security, "Private Cloud Compute Security Guide: Non-Targetability" (fetched 2026-12-10). https://security.apple.com/documentation/private-cloud-compute/nontargetability
9. Apple Security, "Private Cloud Compute Security Guide: Anonymous Request Routing" (fetched 2026-12-10). https://security.apple.com/documentation/private-cloud-compute/requestflow
10. Apple Security, "Private Cloud Compute Security Guide: Appendix: Apple Intelligence Report" (fetched 2026-12-10). https://security.apple.com/documentation/private-cloud-compute/appendix_appleintelligencereport
11. Apple, "Privacy Policy" (fetched 2026-12-10). https://www.apple.com/legal/privacy/en-ww/
12. Apple Developer, "Adding server-side intelligence with Private Cloud Compute" (DocC JSON fetched 2026-12-10). https://developer.apple.com/documentation/foundationmodels/adding-server-side-intelligence-with-private-cloud-compute
13. Apple Developer, "PrivateCloudComputeLanguageModel" (DocC JSON fetched 2026-12-10). https://developer.apple.com/documentation/foundationmodels/privatecloudcomputelanguagemodel
14. Apple Developer, "com.apple.developer.private-cloud-compute" (DocC JSON fetched 2026-12-10). https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.private-cloud-compute
15. Apple Developer, "Accessing Private Cloud Compute" (fetched 2026-12-10). https://developer.apple.com/private-cloud-compute/
16. Apple Developer, "App privacy details on the App Store" (fetched 2026-12-10). https://developer.apple.com/app-store/app-privacy-details/
17. Apple Developer, "App Store Review Guidelines", section 5.1 (fetched 2026-12-10). https://developer.apple.com/app-store/review/guidelines/
18. Apple Support, "Get started with the next generation of Apple Intelligence" (121115, fetched 2026-12-10). https://support.apple.com/en-us/121115
19. Apple, "Apple Intelligence Usage Terms", published 2026-09-09 (fetched 2026-12-10). https://support.apple.com/en-us/148587
20. Apple Security, "Expanding Private Cloud Compute", 2026-06-08 (fetched 2026-12-10). https://security.apple.com/blog/expanding-pcc/
21. Apple Security, "Private Cloud Compute Security Guide: Google Cloud Stateless Inference" (fetched 2026-12-10). https://security.apple.com/documentation/private-cloud-compute/googlecloudstatelessinference
22. Tallylane prior research note, "iPhone 12 Pro Max: Foundation Models and PCC eligibility", 2026-12-08 (internal, not an Apple source). [docs/research/iphone12-pcc-eligibility.md](iphone12-pcc-eligibility.md)