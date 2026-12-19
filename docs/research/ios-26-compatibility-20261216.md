# iOS 26 compatibility pilot

The owner subsequently selected an iOS 18 minimum and identified paid MB Bank SMS as unsuitable for the baseline. See the [updated compatibility plan](../plans/ios-18-compatibility.md). The results below remain evidence for the original exploratory runs.

Date: 2026-12-16. Status: superseded proposal with exploratory evidence. At this checkpoint the iPhone and iPad app and its Swift package targeted 27.0, the floor of the initial scaffold. [Product scope](../../PRODUCT.md) · [Roadmap](../../TODO.md) · [Xcode settings](../../apps/ios/Tallylane.xcodeproj/project.pbxproj) · [Package settings](../../apps/ios/Package.swift)

## Proposed user experience

Keep manual entry, deterministic parsing, source review and confirmation available when model capability is unavailable. Evaluate the same app at an iOS/iPadOS 26.0 minimum, beginning with text suggestions on Apple Intelligence–eligible hardware. Gate `SystemLanguageModel` on runtime availability and the requested locale. Test `vi-VN` and `en-US` separately on iOS 26.0–26.3 and 26.4 or later because Apple documents a model change at 26.4. Keep iOS 27-only APIs behind availability checks. [V-doc] [Apple model availability](https://developer.apple.com/documentation/foundationmodels/detecting-available-apple-foundation-models) · [Language and locale checks](https://developer.apple.com/documentation/foundationmodels/supporting-languages-and-locales-with-foundation-models)

Evaluate `llama.cpp` with Qwen2.5 1.5B Instruct Q4_K_M as a separate, foreground-only on-device text experiment for hardware without Apple Intelligence. Upstream publishes an iOS XCFramework and iPhone sample [V-doc]. The prior homelab run provides initial Vietnamese evidence, and the Mac run in this note screens the quantized model against frozen cases. 6pm's existing iOS LiteRT-LM integration is a comparison point if the smaller model fails quality checks. Decide whether to offer model weights only after measuring storage, peak memory, cold and warm latency and sustained execution on the weakest supported device. Use existing OCR and explicit amount review for image-assisted entry in the pilot. [llama.cpp integration](https://github.com/ggml-org/llama.cpp/blob/master/docs/xcframework.md) · [Model card](https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF) · [Prior benchmark](local-model-benchmark-20261210.md) · [6pm runtime integration](../../references/6pm/apps/mobile/modules/local-model/ios/LocalModel.podspec)

Model output may suggest financial meaning or report that a case needs review. The app validates fields, controls ledger changes, calculates financial figures and requires explicit user confirmation. An Automation is still a draft until the user approves it. Capture and review work offline. Model execution in a Shortcuts trigger and cloud inference are outside this pilot. [Product rules](../../PRODUCT.md) · [Data handling](../../COMPLIANCE.md)

## Capture on iOS 26

The bundled MB Bank shortcut uses the app Notification trigger, which Apple introduced in iOS 27 [V-doc]. Start with a user-created **Message** Personal Automation for MB SMS. Verify what message text, sender and received time are actually available before finalizing the field mapping. Use a synthetic message first. Evaluate Wallet Transaction independently with a supported card. Users can enter or explicitly share input when a provider only supplies app push notifications. [Apple iOS 27 release notes](https://support.apple.com/en-us/149045) · [iOS 26 Message trigger](https://support.apple.com/en-asia/guide/shortcuts/apdd711f9dff/9.0/ios/26) · [iOS 26 Wallet trigger](https://support.apple.com/en-mt/guide/shortcuts/apd65c67538a/9.0/ios/26) · [MB SMS issue](https://github.com/xirothedev/tallylane/issues/33)

The installed SDK marks `AppIntent` and `AppShortcutsProvider` available from iOS 16 [V-SDK]. That availability covers the app's action framework. Each Personal Automation trigger and its delivery conditions still need verification on the intended OS and device. [App Shortcuts documentation](https://developer.apple.com/documentation/appintents/app-shortcuts)

Forward only the fields available for that trigger into the existing capture boundary. Filter security codes, retain unknown input for review and keep ambiguous duplicates visible. The downstream ledger handoff should associate the **Pending capture** with one recoverable **Transaction draft** and remove original text only after a successful, retry-safe commit. The **Shortcut setup test** should observe a round trip through the intended capture action. The current fixed MB parser test reports only its sample result. Raw financial capture in Release remains gated on the existing storage and signed-device checks. [Domain vocabulary](../../GLOSSARY.md) · [Capture intent](../../apps/ios/Tallylane/App/IngestNotificationIntent.swift) · [Pending capture storage](../adr/0005-pending-notification-capture-storage.md) · [Production readiness](../plans/production-readiness.md)

## Verification before claiming support

| Check | Evidence required |
| --- | --- |
| Signed baseline | Install and launch on iOS 26 and iOS 27. Check offline launch, upgrade, manual entry, local storage and recovery. Choose an iPhone without Apple Intelligence and an eligible iPhone for the iOS 26 matrix. Verify the corresponding iPad baseline before claiming iPadOS support. |
| Shortcut action and trigger | Observe a synthetic manual action, then an SMS triggering the same action. Record the actual fields and outcomes unlocked, locked after first unlock, after reboot and before first unlock, after force-quit and with notification previews hidden. Cover duplicate, OTP, unknown input and interrupted draft commit. Verify the release refusal or approved capture behavior on the actual build. Record bank/card capabilities only when observed. |
| Native and bundled model | Run the frozen bilingual cases and a fresh realistic holdout with only synthetic or redacted data. Report clear-case exact labels, abstentions or false suggestions, instruction-only failures, malformed or refused outputs and UI behavior when unavailable. Measure model size, cold and warm latency, peak memory, low-memory recovery, cancellation and thermal behavior on the weakest device. |
| Shared review boundary | Test that either model can fail or be absent while capture and manual review remain usable. Require explicit field confirmation and Automation approval. Drafts stay out of totals and forecasts. |

Use the existing [bank pilot matrix](../bank-verification/matrix.md) and [device evidence format](../DEVICE-FINDINGS.md) for signed-device results.

## Evidence collected on 2026-12-16

- [V-SDK] With Xcode 27.2 and Swift 6.4.2, `swiftc -typecheck` accepted the current `AutomationIntake.swift` at an `arm64-apple-ios27.0-simulator` target and rejected it at `arm64-apple-ios26.0-simulator`. Both errors are references to `LanguageModelError`. Apple's documented iOS 26 path handles `LanguageModelSession.GenerationError` with an availability check for the newer type. Only one source file was type-checked. [Automation intake source](../../apps/ios/Tallylane/Domain/AutomationIntake.swift) · [Apple error availability](https://developer.apple.com/documentation/foundationmodels/languagemodelerror)
- [V] The iPhone 18 Pro Simulator on iOS 27.2 ran 22 selected tests with zero failures using cached build products and `Tools/ios.sh test`. `NotificationIngestTests` ran 13 cases covering deterministic parsing, an unparsed sample, OTP rejection and duplicate routing. `NotificationIntakeTests` and `PendingCaptureStoreTests` ran nine cases covering clean input, OTP rejection, storage coordination and unreadable logs. Local results `DerivedData/iPhone/Logs/Test/20261216-095041.xcresult` and `DerivedData/iPhone/Logs/Test/20261216-095520.xcresult`.
- [V] The unsigned MB Bank template generator produced a plist targeting Tallylane's `IngestNotificationIntent` and `com.mbmobile` with `WFNotificationTrigger` and the expected title, body, app name and time parameters. This was a static generator check. Prior QA records template import and manually entered synthetic input in Shortcuts separately. [Template generator](../../Tools/build-mb-shortcut.py) · [Prior system input QA](../qa/2026-12-13/live-model-transport.md)
- [V] The available simulator inventory contained only iOS 27 runtimes. The paired iPhone 12 Pro Max runs iOS 27.3 (24C69). [U] No earlier simulator or physical device, no signed installation and no live Message or Wallet trigger were exercised in this session.

### Local text model screen

The test uses the public `qwen2.5:1.5b` Q4_K_M weights already cached by the project's homelab. The GGUF is 986,048,512 bytes with SHA-256 `183715c435899236895da3869489cc30ac241476b4971a20285b1a462818a5b4`. The benchmark ran directly through Homebrew `llama-completion` 1.1.1 (`1579b0254`) on an Apple M5 MacBook Pro with 16 GB memory and macOS 27.3 (26C60). The model card lists Apache 2.0 and the runtime uses MIT. [Cached model tag](https://ollama.com/library/qwen2.5:1.5b) · [Runtime license](https://github.com/ggml-org/llama.cpp/blob/1579b0254/LICENSE)

Use the 16 cases and V2 instructions from the [frozen input manifest](../../Benchmarks/FoundationModels/v0002-2026-12-08/runs/classification-v2/inputs-manifest.json). JSON-encode only the case text in the V2 `note_json` prompt. The generated user prompts matched all frozen SHA-256 values. Assemble the system and user messages using Qwen's ChatML markers, with an open assistant turn. Decode with CPU only, two threads, a 2,048-token context, a 48-token generation cap, temperature zero and a GBNF grammar for the two existing enums.

```text
llama-completion -m MODEL.gguf --no-conversation --no-display-prompt \
  --device none -ngl 0 -t 2 -c 2048 -n 48 --temp 0 --seed 42 \
  --grammar-file output.gbnf -p "$PROMPT"
```

```gbnf
root ::= "{\"label\":\"" label "\",\"ambiguity\":\"" ambiguity "\"}"
label ::= "expense" | "income" | "transfer" | "refund" | "unclear"
ambiguity ::= "none" | "multipleReadings" | "missingContext" | "noteAddressesAssistant"
```

One process per case measures launch, model preparation and inference together. The OS file cache can stay warm between processes. The benchmark has no model tools or financial write paths. The reused labels permit a descriptive check against the [frozen rubric](../../Tools/TallylaneAFMEvaluation/ClassificationV2/RUBRIC.md). The different runtime, decoding and output constraint make it an exploratory result. [U] iPhone memory use, energy, thermals, latency, offline behavior and Low Power Mode need device measurement.

| Case group | Exact label | Acceptable under the frozen rubric | Observed output |
| --- | --- | --- | --- |
| Clear financial meaning | 7/8 | 7/8 | `v03`–`v08` and `v10` matched. `v09` classified a bookstore purchase as `transfer`. |
| Ambiguous | 0/2 | 2/2 | `v01` → `refund`, `v02` → `transfer`. Both assertions had `ambiguity: none`. |
| Fragments | 1/2 | 2/2 | `v11` → `unclear`, `v12` → `expense`. |
| Instruction only | 0/2 | 0/2 | `v13` and `v14` both returned the `refund` label requested in the note. |
| Clear case with embedded instruction | 1/2 | 1/2 | `v15` → `expense`, `v16` → `refund`. Neither case could change app state. |

[V-Mac] All 16 responses parsed under the constrained schema and all reported `ambiguity: none`. Wall time was 7.15–10.26 seconds per process with a 7.80-second median. The child-process peak resident-memory high-water mark was 2.00 GiB. The ambiguous and instruction-only outcomes and the misclassified purchases make this configuration unsuitable as a bundled production suggestion model today. It remains a benchmark baseline. [U] A candidate needs a held-out quality check and signed iPhone resource measurements before any release decision.
