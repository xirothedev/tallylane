# iPhone 12 Pro Max: Foundation Models and PCC eligibility

Research date: 2026-12-08. This note concerns direct use of Apple's
Foundation Models framework, not every possible server or AI product.

## Findings

- [V-doc] Apple's [Apple Intelligence requirements](https://support.apple.com/en-us/121115)
  list iPhone 15 Pro models, iPhone 16 models and later eligible models, but
  not iPhone 12 Pro Max. Supported OS version alone does not add unsupported
  hardware to that list. Language and region are additional conditions.
- [V-doc] Apple's [server-side Foundation Models guidance](https://developer.apple.com/documentation/foundationmodels/adding-server-side-intelligence-with-private-cloud-compute)
  explicitly says Private Cloud Compute (PCC) through
  `PrivateCloudComputeLanguageModel` is available only on devices supporting
  Apple Intelligence. Thus iPhone 12 Pro Max is not eligible for this direct
  PCC path under the documented requirements, even though inference would
  run on Apple's servers rather than on the phone. The conclusion is based on
  documentation, not a device availability check.
- [V-doc] Apple additionally requires eligibility and a managed PCC
  entitlement for the app; the availability property can report ready even
  when entitlement authentication is missing. A readiness check alone is
  therefore not authorization to send a request. See Apple's
  [PCC access page](https://developer.apple.com/private-cloud-compute/) and
  [availability guide](https://developer.apple.com/documentation/foundationmodels/detecting-available-apple-foundation-models).
  No entitlement was requested and no PCC request or device check was made.
- [V-SDK] The installed iPhoneOS 27.0 SDK declares
  `PrivateCloudComputeLanguageModel` available from iOS 27 and includes
  `deviceNotEligible` and `systemNotReady` availability reasons. SDK symbol
  availability alone does not establish hardware eligibility, entitlement,
  network, regional availability, or behavior on the physical phone.
- [I] For this iPhone, preserve the existing local, non-AI workflow and show
  honest availability rather than sending content to PCC or silently
  selecting a third-party service. The owner's later third-party LLM direction
  is not a selected or approved provider. Any remote option needs a separate
  privacy, authorization, cost, security, and user-consent review; no real
  financial content is authorized for it here.

The user's iPhone was previously identified as an iPhone 12 Pro Max. No new
build, locked-state test, physical-device operation, cloud deployment, or PCC
call was performed for this check.
