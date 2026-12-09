# Build and test performance

Why agent-driven Xcode builds can stay light, and how to keep them that way.

## Mechanism

Xcode 27 exposes its own tools to agents through `mcpbridge`
(`/Applications/Xcode.app/Contents/Developer/usr/bin/mcpbridge`). An agent
running inside Xcode calls `Build Project`, `Get Test List`, `List Run
Destinations` and `Switch Run Destination`; the work happens in Xcode's build
system, not in a new shell process per command.

That build session is light because:

- **Warm DerivedData.** The project builds into `DerivedData/iPhone`, so only
  changed files recompile. [V]
- **Compilation cache.** Xcode 27 keeps a content-addressed cache at
  `~/Library/Developer/Xcode/DerivedData/CompilationCache.noindex`
  (`COMPILATION_CACHE_CAS_PATH`, `COMPILATION_CACHE_KEEP_CAS_DIRECTORY=YES`). [V]
- **Capped concurrency.** The observed command passes `-jobs 1
  -parallel-testing-enabled NO`, so at most one compile task runs. [V]
- **Build once, test many times.** `build-for-testing` writes an `.xctestrun`;
  tests then run with `test-without-building`. [V]
- **Targeted tests.** A run can be limited to the test class that changed. [V]

A raw `xcodebuild` from an agent loses these defaults: it compiles with one job
per core (10 here), may use a cold DerivedData directory, runs `test` (build
and test together) repeatedly, and several agents can start builds at the same
time. That is what pins every core at 100%.

Memory matters too: this 16 GB machine was observed with 5.5 GB of swap used
and many worktrees, simulators and apps open. A beachball can be memory
pressure, not CPU.

## Use the wrapper

`Tools/ios.sh` applies the same defaults outside Xcode:

```sh
Tools/ios.sh build                         # build-for-testing; skips docs-only changes
Tools/ios.sh test --only-testing TallylaneTests/NotificationIngestTests
Tools/ios.sh test --all                    # full suite, explicitly
Tools/ios.sh status
Tools/ios.sh cleanup                      # shut down Tallylane Verify simulators
```

- One build at a time: a lock in the shared git directory serializes builds
  across worktrees.
- `-jobs 1` by default; set `TALLYLANE_XCODE_JOBS=4` or pass `--jobs 4` for a
  foreground build.
- `build` skips when no build-affecting file changed (documentation-only edits
  included); `--force` overrides.
- `test` builds first only when no `.xctestrun` exists, and shuts the
  simulator down afterwards unless it was already booted or `--keep-booted`
  is passed.
- No clean builds. Delete `DerivedData/iPhone` only through
  `Tools/ios.sh cleanup --derived-data --yes`.

Prefer `Tools/test-linux.sh` (or the `homelab` machine) for portable logic
before using a simulator; see
[cross-platform testing](cross-platform-testing.md).

## Host hygiene checklist

Optional, machine-level (not enforced by the repository):

- Keep one simulator booted at a time; `xcrun simctl shutdown all` when done.
- Close unused Xcode windows and worktrees; each can hold its own index.
- Pause SwiftUI previews when not editing UI; they rebuild continuously.
- Do not run two agents' Xcode builds concurrently; the wrapper's lock is per
  checkout, not per machine.
- Check memory pressure (`vm_stat`, `sysctl vm.swapusage`) before assuming CPU.

## Evidence

Observed on 2026-12-09 with Xcode 27.2 (27B52) on a 10-core, 16 GB Mac:
[V] `mcpbridge` exists; `DerivedData/iPhone` was written the same day; the
compilation-cache settings above resolve in `xcodebuild -showBuildSettings`;
the pasted Xcode command contains `-jobs 1 -parallel-testing-enabled NO`;
`ONLY_ACTIVE_ARCH` resolves to `YES` for a concrete simulator destination.

[V] Measured through the wrapper: a one-file Swift change rebuilt in 7.4 s
with `-jobs 1` (5.0 s user + 2.1 s sys) and 7.0 s with `-jobs 10`
(4.8 s + 2.1 s); the edit was too small to parallelize, so the cap costs little
on incremental work and matters on full builds. A targeted test class
(8 tests) passed in 131 s wall time using only 3.2 s of CPU - simulator boot
dominates, not compilation.

[I] The CPU difference comes from those defaults, not from a lighter compiler.