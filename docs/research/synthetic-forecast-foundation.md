# Synthetic forecast calculation foundation

This is a DEBUG-only, synthetic calculation and preview experiment, not a
production forecast or permission to process financial data. Its caller must supply
explicitly confirmed settlement matches, a selection among competing estimates,
and a consistent snapshot of synthetic source states. A missing, deleted, or
stale selected source suppresses the affected currency's complete total and
is reported separately. A stale linked payment cannot silently settle an
occurrence. The calculator does not itself prove the caller-supplied source
states or values, or validate them against the ledger. It does not infer payment
matches or choose between competing estimates. Unconfirmed transactions and
unselected estimates also prevent a complete total for that currency. An
incomplete coverage flag prevents all complete totals. Inputs are kept in
integer minor units and totals fail on overflow. Results preserve the supplied
synthetic source IDs, positive versions and assumptions.

`SyntheticForecastPeriod` independently determines a Gregorian calendar month
in an explicitly selected time zone, defaulting to `Asia/Ho_Chi_Minh`, with a
half-open `[start, end)` membership rule. A DEBUG-only synthetic ledger adapter
now applies that period and an as-of time to current ledger values from one
snapshot and flags requested sources that are missing, stale, deleted, or
future-dated within the period. Its actual-only helper **never** emits a
complete forecast total, even for clean records: settlement matching and
remaining coverage are not yet connected. The lower-level forecast calculator
still receives already-selected undated inputs and does not itself apply the
period. Neither method wires payment allocation or real data. Its bounds use
Foundation's documented calendar
interval, but deliberately do not use `DateInterval.contains`, because Foundation
documents `DateInterval` as closed. [Apple Calendar](https://developer.apple.com/documentation/foundation/calendar/dateinterval(of:for:));
[Apple DateInterval](https://developer.apple.com/documentation/foundation/dateinterval).

`SyntheticForecastReconciliation` is a separate DEBUG-only arithmetic helper
for explicitly confirmed payment allocations. It accepts previously selected
synthetic occurrences and can apply multiple payments, including payments
before the current month, or explicitly split one payment among occurrences.
It reports unpaid, excess, and partly allocated amounts; rejects invalid dates,
duplicate IDs, mismatched currencies, over-allocation, and overflow; and does
not change the original estimate. Its caller is responsible for source and
match validation. It does not itself calculate current-period actual spending,
mark an excess as reviewed, infer a match, handle refunds, or connect its
output to the existing forecast calculator. It must not be treated as a
complete forecast or a payment approval.

`SyntheticForecastFixtureAssembler` is a DEBUG-only integration experiment
combining a synthetic ledger snapshot, a reporting period, caller-selected
fixture estimates, and caller-supplied confirmed allocation fixtures. Its
period and matching coverage are attestations by the fixture caller, not
automatically proven facts. It subtracts prior and current confirmed payment
allocations from estimates, counts only in-period ledger actuals, preserves
the selected estimate, payment, and allocation-decision source references,
and withholds a total for overpayment or partly allocated payments. Fixture
decision evidence must identify the matching payment revision, selected
estimate identity and source revisions, and a current decision source; missing,
stale, conflicting, or mismatched evidence suppresses the total. The caller
still supplies those source states; the experiment does not prove that they
are authoritative. Missing/stale ledger or selected estimate sources and
incomplete matching fall back to actuals without a forecast total. A separate
DEBUG-only screen uses it with an in-memory fixture;
it is not connected to a production forecast screen, user data, source-revision
revalidation after the snapshot, or production approvals.

## Dependency evaluation

The existing project `Money` type and checked integer addition already cover
the limited per-currency operation in this experiment. A current-source review
of [Swift Currency](https://github.com/peek-travel/swift-currency/tree/cb6704c48f6f5ea4d5e63b0df9857b3c34ed3ffd)
found an MIT-licensed Swift package with no runtime dependencies in its package
manifest. Its [currency values](https://github.com/peek-travel/swift-currency/blob/cb6704c48f6f5ea4d5e63b0df9857b3c34ed3ffd/Sources/Currency/CurrencyValue.swift)
are Decimal-based and its minor-unit conversion documents truncation; the
[addition operator](https://github.com/peek-travel/swift-currency/blob/cb6704c48f6f5ea4d5e63b0df9857b3c34ed3ffd/Sources/Currency/CurrencyValue%2BArithmetic.swift)
does not expose this experiment's checked `Int64` overflow result. The package
does not implement Tallylane's explicit settlement and estimate-selection
rules. Therefore it was not added for this narrowly scoped integer aggregation.
This source review is not a security audit, a platform compatibility test, or a
decision against evaluating the package for future rounding and currency work.
Context7 did not return a matching library for this package; the linked upstream
source and manifest were inspected instead. No new dependency was installed.

For month-boundary support, [SwiftDate](https://github.com/malcommac/SwiftDate)
was also evaluated. Its documentation describes region-aware dates and month
starts; its [manifest](https://github.com/malcommac/SwiftDate/blob/5d943224c3bb173e6ecf27295611615eba90c80e/Package.swift)
declares iOS 13 or later and no package dependencies, and its
[license](https://github.com/malcommac/SwiftDate/blob/5d943224c3bb173e6ecf27295611615eba90c80e/LICENSE)
is MIT. The public repository's default-branch head was
`5d943224c3bb173e6ecf27295611615eba90c80e` dated 2022-09-12 when checked on
2026-12-08; repository-wide `pushed_at` was 2023-09-19. Those observations do
not prove a maintenance or security status. The package was not added for this
narrow helper: Foundation already supplies the required region-specific month
interval, and the prototype still must explicitly define the half-open end.
No SwiftDate security audit, iOS 27 compatibility test, or user-data handling
evaluation was performed; a later need may warrant reevaluation.

## Verification

On 2026-12-08, 14 targeted forecast tests passed in a locally hosted,
network-disabled Swift 6.3.2 Linux ARM64 container. The tests include explicit
time-zone boundaries, leap year and daylight-saving transition, and synthetic
current/stale/deleted/missing source states. Snapshot and log:
`LocalExports/SyntheticForecastSourcesV2-nA0gZu/test.log`; unchanged three-file
input-manifest digest
`ae500b69b006e764c65038891ccc99d1f5682fbcf0ee00fde5ec0c1b45e4ca85`.

The matching three source-file hashes appeared in the iOS Simulator regression
input manifest. On Xcode 27.0, 33 selected forecast, spending calculation,
amount-input and transaction-input tests passed on the dedicated iOS Simulator:
`LocalExports/SyntheticForecastPeriodSources-3ADDB771-604E-4F8E-B524-3E74F5CBCB99.xcresult`.
The unchanged full selected input-manifest digest was
`1ccb76dcee83f8626413e8ab00a39f30077b9b8edcd21eef697ad946e64f414c`.
The wider test-target compilation emitted pre-existing main-actor warnings in
`ChatComposerMarkedTextPolicyTests.swift`; those remain unresolved. The two
source-status and period additions use synthetic inputs and are not integrated
with ledger source verification, a forecast UI, or a physical device.

At a later checkpoint, the synthetic ledger repository gained a point-in-time
read of source status and current ledger values from a single `queue.read`.
GRDB 7.12.1 is pinned at revision `ba709ef3c4976c5bde0eea7e997d6a7e31ac1c8d`;
the exact checked-out documentation states that isolated reads are wrapped in a
transaction and see a stable state. Context7 served nearby 7.12.0 documentation
for the same guarantee. This does not validate estimates from non-ledger
sources, bind arbitrary caller-supplied amounts to the snapshot, or ensure an
older snapshot remains current after a transaction changes. No real data is
connected.

The targeted Simulator run at
`LocalExports/SyntheticForecastLedger-AC5D2B81-E3DC-4C49-BD9E-310385D94CE2.xcresult`
executed 51 selected tests: 50 passed and one protected-storage metadata test
was skipped because the Simulator did not expose that metadata. The new ledger
snapshot test passed; it covers record revisions, deleted/missing sources and
the exclusion of an old source from the synthetic calculator, not concurrent
writers, a forecast UI, or physical-device behavior. The unchanged selected
full input-manifest SHA-256 was
`eb304333702053f4bb0a07e049180d8b99edfe56e2ae73b2de36ecb0d54e5b40`.

The separate allocation helper passed seven targeted tests in a locally hosted,
network-disabled Swift 6.3.2 Linux ARM64 container using the three-file snapshot
manifest digest `64c822d7787c1eb8560625eed260b0bf9926bdb97a3610f8012b15d52b4cbd41`;
log `LocalExports/ForecastReconciliationFinal-OE0GmB/test.log`. The three
source-file hashes matched the next iOS Simulator input manifest.

The corresponding Simulator regression result is
`LocalExports/ForecastReconciliation-D79DD20F-EE1E-48B9-B2C4-16CDA3E60BC6.xcresult`;
58 selected tests executed, 57 passed, and the existing protected-storage
metadata test was skipped because the Simulator did not expose the metadata.
The unchanged selected full input-manifest digest was
`f0a15c62f3c09d1fd13739025d287fdb2f1d06c88938aa65d222d416328587d6`.
Pre-existing Chat marked-text main-actor warnings were emitted while compiling
the wider test target. The allocation helper and its tests have not been
integrated into the forecast calculation or verified on a physical device.

At a later checkpoint, 21 forecast and allocation tests passed in a locally
hosted Linux ARM64 container against the five-file manifest digest
`1a8ac05272b8bff6978ece5868eb6109576765ed897922bddb33a6b58f5e564c`;
log `LocalExports/ForecastPortableCombined-eMtp36/test.log`. The same five file
hashes matched the iOS input manifest. The corresponding iOS Simulator run at
`LocalExports/ForecastPeriodLedger-7E49F0E5-1BCA-4760-8FAF-556DCC07D999.xcresult`
executed 59 selected tests: 58 passed and the protected-storage metadata test
was skipped. Its unchanged full input-manifest digest was
`6d4cd969d38b49c1f9c84a2c3da908ef36abf4563ab6a2a0f5fcb81772b62e23`.
The new synthetic ledger-input test covers month boundaries, explicit time-zone
changes, unknown sources, future dates, and an invalid zero amount. It does not
exercise a real-data store, concurrent source changes, allocation integration,
or a forecast UI. No physical-device test was performed for this checkpoint.

At the next checkpoint the adapter's calculation was restricted to actuals
only: it always suppresses the complete total until settlement matching and
remaining coverage are safely connected. A targeted iOS Simulator regression
at `LocalExports/ForecastActualsGate-6392B127-C005-4030-8F06-3DFDAB486844.xcresult`
executed 59 tests: 58 passed and the protected-storage metadata test was skipped.
The unchanged full input-manifest digest was
`36ad58ff9e96de3ba5b60731464660d117d982e5fdc51ab39e6c54cca78ed1b0`.
The five portable test source hashes still matched the Linux run above. This
is not a production forecast, UI, or real-device verification.

The later fixture assembler checkpoint executed 64 selected iOS Simulator
tests: 63 passed and the same protected-storage metadata case was skipped.
Five assembler tests passed for a prior-month plus current-month payment,
one explicitly split payment, excess/unallocated payments, unconfirmed
actuals, stale source/estimate and unresolved match handling. Result:
`LocalExports/ForecastAssemblerSafety-61009962-5CD1-49A9-8B2A-D213F2551391.xcresult`;
the unchanged full input-manifest SHA-256 was
`c663690cee5393884e1b51959cb74831cf2475417450ee4b27026b47975cf7d5`.
The five portable-source hashes matched the 21-test Linux checkpoint above;
the ledger-backed assembler itself was only tested on iOS Simulator, not
Linux or a physical device. At that checkpoint, allocation decisions did not
carry their own source references. The later fixture-evidence checkpoint below
checks supplied references but does not persist or authoritatively resolve
them. Estimate period membership is caller-attested, and coverage remains a
fixture-provided assertion. These limits prevent use with actual financial
data or claims of a complete forecast.

The subsequent decision-evidence checkpoint ran 25 selected ledger tests on
iPad Simulator: 24 passed and the known protected-storage metadata test was
skipped. The new test covers missing, stale, deleted, contradictory, and
mismatched decision evidence; an English synthetic preview UI test also passed.
Result: `LocalExports/ForecastDecisionEvidenceIPad-A7555573-B487-4D89-A074-AF5CD55BDBF2.xcresult`;
unchanged selected input-manifest SHA-256
`849678cb52ee236bf8b782aeac8bb64af77aaf827d30ba2e34c672d9e89b1d10`.
The decisions, state assertions, estimates, and allocations are all supplied
by synthetic fixtures; no persisted decision record, atomic snapshot across
registries, production coverage, or real-device verification is established.

An additional iPhone Simulator checkpoint extended the same decision-evidence
test to missing approval and zero-version decisions. It passed that test, two
compiled-app localization tests, and all three selected preview UI tests:
`LocalExports/ForecastDecisionEvidencePhone-D8803F94-06E3-4D29-92B4-B9529341A296.xcresult`.
The unchanged selected input-manifest SHA-256 was
`46abc352ff5428151f9c97743831dfb279d1238eb2c41a15fc0c4dc488dbdd5d`.
The same caller-attestation and production-data limits still apply.

The app also contains a `--synthetic-forecast` DEBUG-only preview. It uses a
fixed in-memory February 2025 fixture and can toggle a missing synthetic
estimate source. It shows a known actual amount, withholds remaining and total
figures when that source is unavailable, and links to synthetic source detail
when available. It is not connected to user data, production navigation,
persisted time-zone settings, real estimates, or a model. Source compilation
guards exclude this launch path from Release. The initial preview checkpoint
had not yet been verified by a Release build; a later build is recorded below.
The UI is a prototype, not owner-approved design.

The first iPhone Simulator UI run
(`LocalExports/ForecastPreviewPhone-B9F6061F-40AB-4893-A79F-336D7902C4E7.xcresult`;
input-manifest digest
`489949e05eeb3164894c9ee9d632043e7ba636923b245541b79dc0b6f1b2a8ae`)
passed the English fixture and normal-launch checks but failed the Vietnamese
accessibility-size test when it looked for the incomplete-state label before
scrolling. The synthetic launch at that text size showed the disclosure
occupying most of the initial viewport; it did not establish that the label
could not be reached. Xcode then spent about 27 minutes collecting diagnostics
and reported a 600-second diagnostic timeout. The failed run is retained and
must not be reported as a passing accessibility test. A subsequent test change
scrolls to the label before asserting it; its targeted iPhone Simulator run
passed at
`LocalExports/ForecastPreviewAccessibility-4CAAE1C6-9E3B-4C81-BD4F-10B09D06255B.xcresult`.

The fixture disclosure was then shortened without disabling larger text. A
later iPhone Simulator run passed all three targeted UI tests (English fixture
and source detail, ordinary launch exclusion, Vietnamese accessibility-size
scrolling) and both compiled-app localization tests. Result:
`LocalExports/ForecastPreviewPhoneRetry-DCAB9963-9DEB-40D7-89FB-0038818F4B9B.xcresult`;
unchanged full input-manifest SHA-256
`257723714234004834d2d348d2b8da681409577dac722ae8e42b29e7545f313d`.
This tests selected interactions on one iPhone Simulator, not VoiceOver, an
iPad, a real device, production data, or owner approval of the UI.

On review of a synthetic accessibility-size screenshot, the label “device
time zone” was found to be inaccurate because the preview uses a fixed
forecast time zone. It was changed to “forecast time zone” in Vietnamese and
English. A test first queried the label as `StaticText` and failed after
scrolling (`LocalExports/ForecastPreviewTimezone-4B68A925-3813-4C66-85FE-7E8893F74B44.log`);
its process was bounded at 180 seconds after the earlier Xcode diagnostics
hang, so that run is not a pass. The row then gained an explicit accessibility
identifier and the test retained an assertion about the actual Vietnamese label.
The targeted test passed at
`LocalExports/ForecastTimezoneAX-91186CC5-28C4-48A8-A5BD-668359445D40.xcresult`;
its input-manifest digest was
`0286972812bc9c598430ea4edb7e4fd166c42d91338e94019cceebd4104091cb`.
The server restarted while its wrapper was running; the underlying test process
completed successfully, and a post-restart manifest comparison confirmed the
selected inputs were unchanged. This is one targeted Simulator test, not a
VoiceOver or physical-device result.

The final iPhone preview checkpoint passed three selected UI tests and two
compiled-app localization tests. The UI checks now compare the synthetic
400,000 / 600,000 / 1,000,000 VND values, open the fixture source, then remove
the source and confirm that the forecast total disappears. They also check
ordinary launch exclusion and the Vietnamese time-zone label at accessibility
text size. Result:
`LocalExports/ForecastPreviewPhoneFinal-71FB8165-8F90-496D-84F8-AEC81A108EF3.xcresult`;
unchanged full input-manifest digest
`1e203c6e983e751780d00d199a751ec6da1be55d75eaf769265b81d5969586d8`.
This is an iPhone Simulator result only and does not prove VoiceOver behavior,
real-device behavior, or production data handling.

The same selected three preview UI tests and two compiled-app localization
tests also passed sequentially on the iPad Pro 11-inch (M5) iOS 27.0 Simulator:
`LocalExports/ForecastPreviewIPad-388D31A6-EEDF-4F3B-A887-51559371A66E.xcresult`.
Its unchanged full input-manifest digest matched the iPhone checkpoint above:
`1e203c6e983e751780d00d199a751ec6da1be55d75eaf769265b81d5969586d8`.
Only one Simulator was booted at a time; the dedicated iPhone Simulator was
shut down without erasing it before the iPad run. This is not a VoiceOver,
landscape/resizable-window, physical-device, real-data, or production-sync
verification; the UI tests explicitly set portrait orientation.

The same source checkpoint also built successfully in Release configuration
for the iPad Simulator, with signing disabled:
`LocalExports/ForecastReleaseGuard-F3DB7A99-ED60-45E3-B2A2-24A16539C613.log`.
This confirms compilation, not runtime behavior or a signed production build.

Eight targeted synthetic tests passed on the dedicated iOS 27.0 Simulator,
including separate currencies, explicit estimate selection, confirmed
settlement exclusion, uncertain inputs, transfers, missing source IDs, and
overflow. Result:
`LocalExports/SyntheticForecastFinal-F29EC0C9-1C29-47D5-8B25-BBDFD982A67C.xcresult`;
the full selected input-manifest SHA-256 was
`6913883815ee468338e1621c7af79527a64505aaa9e630cb239b80e79592b280`,
unchanged across the run. The earlier six-test iOS checkpoint built the wider
test target and emitted pre-existing main-actor warnings from
`ChatComposerMarkedTextPolicyTests.swift`; those warnings are not forecast
test results and remain unresolved.

A subsequent targeted iOS Simulator regression run passed all 27 selected
tests across the synthetic forecast, spending calculations, amount input, and
transaction input. Result:
`LocalExports/SyntheticForecastRegression-BF8264E1-524E-44A5-8F0D-33CF970D87D8.xcresult`;
the unchanged full selected input-manifest digest was the same
`6913883815ee468338e1621c7af79527a64505aaa9e630cb239b80e79592b280`.
Strict Swift-format lint passed for the two new forecast files using the
project's pinned container image.

At a later source checkpoint, source references gained positive version
numbers. A synthetic reference still does not establish that its source exists
or is current. The same eight forecast tests passed in the Linux ARM64
container (`LocalExports/SyntheticForecastSources-mMFFDJ/test.log`; unchanged
three-file input-manifest digest
`5936cbb0dfa059b4c82ce622a9e5ee6a0a70e20385931b3216be4ec2bcb4c0d3`).
The corresponding iOS Simulator regression run passed 27 selected tests:
`LocalExports/SyntheticForecastVersions-EFFF1C68-5F6F-4477-9350-498BF5AEDD76.xcresult`;
unchanged full input-manifest digest
`daec577ce544c56d8932c0810f486e097d8acd94080de3ab0991e364798b71cb`.
The three Linux source-file hashes matched that iOS input manifest. Strict
Swift-format lint passed for the two new source and test files at this later
checkpoint. Neither test run verifies a source's current status or a forecast UI.

The same three implementation and test files passed eight tests in a
temporary Swift package in a network-disabled, resource-limited Swift 6.3.2
Linux ARM64 container. The portable package was assembled specifically for
the test; it is not the project's existing `TallylanePrototype` package.
The three file hashes matched the iOS input manifest, and the Linux source
manifest SHA-256 was
`9368b346ec9d33ddb6c8ec4e224d28fdad1d4c90ba1efefea73ee539d85794ea`.
Logs: `LocalExports/SyntheticForecastLinux-pnosNv/test.log`. The first Linux
attempt copied the wrong files because the shell indexed an array differently
than expected; it failed before the intended tests and is retained at
`LocalExports/SyntheticForecastLinux-PkOwtd/test.log`. `homelab` appeared online
but its worker could not run the requested command, so the Linux container ran
locally. These results do not test a forecast UI or a physical device.

## Remaining work

The experiment must not be represented as a complete forecast. Production use
still needs production source-existence and revision checks against authoritative
values, safe persistent storage, persisted period and time-zone preferences,
input coverage, settlement matching with partial
payments, duplicate review, test coverage for those seams, and a user-facing
explanation of incomplete estimates. Refund rules, forecast windows, minimum
history, and interval methods remain undecided or unverified in the product
documents. No model or external service is involved.
