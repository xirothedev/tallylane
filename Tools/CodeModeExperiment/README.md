# Synthetic Code Mode probe

This Mac-only research tool runs one on-device Foundation Models request. It
passes the generated JavaScript to a temporary QuickJS process and routes its
single synthetic tool through `SyntheticCodeBroker`. It also runs that same
script through the prototype's in-process runtime on macOS. It does not use
PCC, real financial data, or production Automations.
The runner's local profile denies network operations; complete network
isolation is not verified. A model response can be invalid, and the probe
then fails.

Supply the upstream `quickjs-2026-06-04.tar.xz` archive separately. The script
checks its recorded SHA-256 before extracting the core source and license.
The recorded hash identifies the bytes; it is not an independent signature.
The Mac needs Xcode, an available on-device model, and `gtimeout` on `PATH`.

```sh
TMPDIR=/private/var/folders/gs/h6f9nkc50716wx9vzfr70mt00000gn/T/opencode \
  sh Tools/CodeModeExperiment/run.sh /path/to/quickjs-2026-06-04.tar.xz
```

The script creates a new temporary directory and a synthetic sentinel file. It
leaves them in place and prints the directory path. It builds sequentially,
checks selected absent globals and a valid call, rejects ungranted tools,
duplicate and unknown record IDs, and a forged total after a denied call. It
tests one infinite loop, one large allocation, and deep recursion, then
verifies that the model's script returned the expected broker total in both
runtimes. It fails if the model is
unavailable or its output does not meet those checks. It does not download
the archive.

The runner uses a local `sandbox-exec` profile importing Apple's private
`system.sb`. This is not an iOS API, a supported app sandbox, or proof of
complete file, IPC, or network isolation. Engine limits are cooperative and
do not establish protection against native defects. Do not use this tool with
real data, untrusted network access, or production capabilities. The model
output is untrusted. Do not enable model-generated Automation execution based
on this probe. See `docs/research/code-mode-ios-runtime-policy-20261209.md`.
