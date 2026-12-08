# Testing on-device Foundation Models on macOS

Research date: 2026-12-08. Scope: Tallylane's synthetic-only macOS
experiment. The user has not authorized PCC, real financial input, system
setting changes, or physical-iPhone tests. No community-reported workaround
should override these boundaries or be mistaken for an Apple requirement.

## Official sources

- [V-doc] Apple's [model availability guide](https://developer.apple.com/documentation/foundationmodels/detecting-available-apple-foundation-models)
  says to check `SystemLanguageModel.default` first; specialized use cases,
  including `contentTagging`, cannot be available unless the general default
  model is available. Check the specific use case as well. Apple says
  `modelNotReady` most commonly occurs during model download or preparation
  and can have other system causes; retry later. The status alone does not
  prove a download is in progress, a particular failure, or its ETA.
- [V-doc] The [`modelNotReady` reference](https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel/availability-swift.enum/unavailablereason/modelnotready)
  says models download automatically based on factors including network,
  battery and system load. This does not authorize forcing a download,
  changing system settings or repeatedly polling the machine.
- [V-doc] Apple's [macOS 27 Apple Intelligence requirements](https://support.apple.com/en-us/121115)
  list Macs with M1 or later, supported languages and regions, matching device
  and Siri languages, and up to 14 GB of on-device storage for M3-or-later
  Macs with at least 12 GB unified memory. The requirement is not a diagnosis
  of this machine. The documentation says usage may temporarily exceed those
  amounts during and after OS updates. It lists Vietnamese, but individual
  feature and runtime language support can differ.
- [V-doc] Apple's [language guidance](https://developer.apple.com/documentation/foundationmodels/supporting-languages-and-locales-with-foundation-models)
  recommends `supportsLocale(_:)` on the actual model and OS and handling an
  unsupported-language error. A support-list entry is not evidence of model
  correctness in Vietnamese or that an unavailable model can run.
- [V-doc] Apple's [evaluation guidance](https://developer.apple.com/documentation/foundationmodels/evaluating-prompts-to-measure-performance-and-improve-model-responses)
  describes representative test inputs, quality criteria and measurement,
  including adversarial cases. [Instruments guidance](https://developer.apple.com/documentation/foundationmodels/analyzing-the-runtime-performance-of-your-foundation-models-app)
  describes the Foundation Models profiling template. Profiling may retain
  prompt/transcript data, so use only invented inputs and inspect trace privacy
  before sharing; there is no permission to collect real financial content.

## This Mac and proposed diagnostic

[V-local] On 2026-12-08, read-only system queries reported Apple M5, 16 GiB
memory, macOS 27.2 build 26B123, Xcode 27.0 build 27A266a and approximately
38 GiB available on the data volume. These are snapshots, not proof that all
eligibility, language, region or asset-download requirements are met.

[S-worker] The prior experiment tested only the `contentTagging` use case;
its availability was `modelNotReady`, and no inference took place. As the
official guide recommends checking `.default` first, the next diagnostic is
to report `.default` and `contentTagging` availability separately, plus
`vi-VN` and `en-US` locale support, without sending any prompt or using PCC.
An availability check cannot independently establish why assets are not
ready. If both are unavailable, allow the operating system to finish its
work and recheck at a reasonable later time; avoid claiming that sleep,
reboot, toggles, removal of assets, or network changes are guaranteed fixes.

[V-local, S-worker] Kiro ran one availability-only diagnostic using the
macOS 27 SDK on 2026-12-08: both `SystemLanguageModel.default` and
`SystemLanguageModel(useCase: .contentTagging)` returned
`unavailable(modelNotReady)`, and each reported `supportsLocale` true for
`vi-VN` and `en-US`. There was no session, prompt, inference, PCC, settings
change, or explicit download request. The availability gate prevented actual
inference; locale support and eventual model quality remain separate facts.
These are point-in-time results, not evidence of download progress. The
temporary diagnostic was created in a unique directory at
`/var/folders/gs/h6f9nkc50716wx9vzfr70mt00000gn/T/AFMAvailabilityDiag-20261208T144143-9z29AZ`.

When the actual on-device model and requested locale are available, run a
small, explicitly bounded synthetic batch, record environment, model variant,
attempts, errors, abstentions and expected-versus-observed labels, and review
the untrusted-input example without granting the model any write or action
capability. No actual financial records, PCC, provider calls or unattended
background jobs are authorized by this plan. A successful scripted test is not
model inference; a successful on-device prediction is not evidence of
production readiness or representativeness of the 21 cases.

The existing `Tools/TallylaneAFMEvaluation/run.sh` is a developer experiment,
not an official Apple utility. Inspect its output paths before rerunning it;
do not overwrite files or introduce an unreviewed fallback.
[S-worker] At this checkpoint, it writes a binary to the fixed path
`${TMPDIR:-/tmp}/TallylaneAFMEvaluation/run`, which may overwrite a prior
binary or collide with another run. It does not itself bound execution time;
if the model is ready, it can make 21 calls per repetition, with one to five
repetitions. Use a uniquely owned output directory, a timeout and an explicit
bounded invocation after availability is confirmed, without modifying or
deleting existing outputs. Its JSON goes to stdout and should be captured in
a newly created output file. This is not a recommendation to run now while
the model is unavailable.

## Community reports, not verified fixes

- [V-report] In [apple/coremltools #2922](https://github.com/apple/coremltools/issues/2922)
  (2026-11-12), a reporter said an M2 Pro Mac mini on macOS 27.2.1 returned
  `modelNotReady` despite approximately 160 GB free, while two other Macs
  worked. The report establishes neither the cause nor an effective fix.
  Its PCC `systemNotReady` result is a distinct model and is not evidence
  about the cause of this on-device status.
- [V-report] A developer's [ng-native test comment](https://github.com/coralogix/ng-native/issues/1319#issuecomment-6583907052)
  (2026-11-02) says `SystemLanguageModel.default` returned `modelNotReady`
  on macOS 27.0.1, blocking a language-model test. The comment provides no
  established resolution.
- [V-report] In [apfel #491](https://github.com/Arthur-Ficial/apfel/issues/491)
  (2026-09-16), a reporter observed `modelNotReady` on an M4 Pro and showed an
  app labeling a fallback context-window value like a measured value. The
  reporter said Apple Intelligence was not enabled on that machine; this is
  not proof of the current Mac's cause. The useful lesson is to distinguish
  measured readiness from defaults or guessed download status.

These reports are individual experiences, not Apple guidance or controlled
studies. No source above establishes that switching regions, toggling settings,
deleting model assets, installing unofficial downloads, or reinstalling macOS
would resolve this Mac's status. Apple Developer Forums pages mentioned in a
separate community issue could not be directly verified because they returned
a security-check page. Firecrawl discovery returned HTTP 405; the cited
reports were checked through GitHub's public issue API instead.

## Follow-up while plugged in

[V-local] The user confirmed network and power. One additional invocation
of the existing availability-only diagnostic still returned `modelNotReady`
for both default and `contentTagging` and locale support true for `vi-VN` and
`en-US`. The Mac reported AC power, a charged battery and about 39 GiB
available on the data volume. An unauthenticated request to Apple's Support
web page returned HTTP 429, which says nothing conclusive about connectivity to
the model asset service. A system language preference was visible, but the
Siri language and actual asset status were not established programmatically.

[V-report] A [Qiita report](https://qiita.com/sugiyama404/items/932d504c64705a4c1365)
describes a different macOS 27.0.1 system with mismatched Mac and Siri
languages; its author reports seeing Siri preparation after matching them and
eventual availability. This is one self-report, not evidence of this Mac's
cause or permission to change its settings. Apple's Support page separately
specifies matching supported device and Siri languages. Kiro's review did not
find a supported public API for a per-model download progress indicator.
Reading the relevant Siri settings page may clarify whether a mismatch or
preparation message is displayed; it cannot establish asset-service health.

[V-local] A later read-only inspection of System Settings → Siri displayed:
“Apple Intelligence requires that Mac and Siri are set to the same language.
Currently your Mac is set to English (Vietnam) and Siri is set to Vietnamese
(Vietnam).” This verifies an actual language mismatch, consistent with Apple's
published prerequisites, but does not prove it is the only cause of the model
not being ready. No language, region, account, or other setting was changed.
The owner must choose which preference to change before any corrective action.

[V-local] After the owner reported changing Siri to English, an availability
check still returned `modelNotReady` for both models. A subsequent read-only
inspection of System Settings → Siri displayed `English (United States)`,
“Siri is updating. Siri features may be unavailable until the update is
complete,” and “Apple Intelligence assets need to finish downloading.” This
confirms the displayed system state at that time, not download progress, an
ETA, a completed download, or successful inference. The diagnostic did not
change settings or request a manual asset download.

[V-local] On a subsequent owner-requested check after the language change,
both the default and `contentTagging` models returned `available` and each
reported `supportsLocale` true for `vi-VN` and `en-US`. This point-in-time
check establishes readiness and locale-reported support, not actual
inference quality or the exact cause of the earlier unavailability. The Siri
settings page no longer displayed the earlier updating or download text.
