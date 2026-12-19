#!/bin/sh
set -eu

# Synthetic research only. This is not the app's iOS runtime.
if [ "$#" -ne 1 ]; then
  echo "Usage: sh Tools/CodeModeExperiment/run.sh /path/to/quickjs-2026-06-04.tar.xz" >&2
  exit 2
fi
archive=$1
expected=b376e839b322978313d929fd20663b11ba58b75df5a46c126dd19ea2fa70ad2a
if [ ! -f "$archive" ] || [ -L "$archive" ]; then
  echo "The QuickJS archive must be an existing regular file." >&2
  exit 2
fi
actual=$(shasum -a 256 "$archive" | awk '{print $1}')
if [ "$actual" != "$expected" ]; then
  echo "The QuickJS archive does not match the recorded SHA-256." >&2
  exit 2
fi
if [ "$(uname -s)" != Darwin ] || ! command -v gtimeout >/dev/null; then
  echo "This Mac-only probe requires gtimeout." >&2
  exit 2
fi

root=$(CDPATH='' cd -- "$(dirname -- "$0")/../.." && pwd -P)
base=$(CDPATH='' cd -- "${TMPDIR:-/tmp}" && pwd -P)
work=$(mktemp -d "$base/tallylane-code-mode.XXXXXXXX")
work=$(CDPATH='' cd -- "$work" && pwd -P)
case "$work" in
  *[!a-zA-Z0-9/._-]*) echo "Unsupported temporary path." >&2; exit 2 ;;
esac
echo "Synthetic experiment output: $work"
source="$root/Tools/CodeModeExperiment"
broker="$root/apps/ios/Tallylane/Prototype/SyntheticCodeBroker.swift"
before=$(shasum -a 256 "$broker" | awk '{print $1}')
cp "$broker" "$work/SyntheticCodeBroker.swift"

tar -xf "$archive" -C "$work" \
  quickjs-2026-06-04/quickjs.c quickjs-2026-06-04/quickjs.h \
  quickjs-2026-06-04/quickjs-atom.h quickjs-2026-06-04/quickjs-opcode.h \
  quickjs-2026-06-04/dtoa.c quickjs-2026-06-04/dtoa.h \
  quickjs-2026-06-04/cutils.c quickjs-2026-06-04/cutils.h \
  quickjs-2026-06-04/list.h quickjs-2026-06-04/libunicode.c \
  quickjs-2026-06-04/libunicode.h quickjs-2026-06-04/libunicode-table.h \
  quickjs-2026-06-04/libregexp.c quickjs-2026-06-04/libregexp.h \
  quickjs-2026-06-04/libregexp-opcode.h quickjs-2026-06-04/LICENSE
printf '#define CONFIG_VERSION "2026-06-04"\n' > "$work/version.h"
for file in quickjs dtoa libregexp libunicode cutils; do
  env -i PATH=/usr/bin:/bin HOME="$work" TMPDIR="$work" \
    xcrun clang -O0 -include "$work/version.h" -I"$work/quickjs-2026-06-04" \
    -c "$work/quickjs-2026-06-04/$file.c" -o "$work/$file.o"
done
env -i PATH=/usr/bin:/bin HOME="$work" TMPDIR="$work" \
  xcrun clang -O0 -I"$work/quickjs-2026-06-04" -I"$source" \
  -c "$source/bridge.c" -o "$work/bridge.o"
env -i PATH=/usr/bin:/bin HOME="$work" TMPDIR="$work" \
  xcrun swiftc -swift-version 6 -parse-as-library -import-objc-header "$source/bridge.h" \
  "$source/Probe.swift" "$work/SyntheticCodeBroker.swift" \
  "$work/quickjs.o" "$work/dtoa.o" "$work/libregexp.o" "$work/libunicode.o" \
  "$work/cutils.o" "$work/bridge.o" -o "$work/probe"

# system.sb is a private macOS profile. This local probe must not ship in an app.
cat > "$work/profile.sb" <<EOF
(version 1)
(deny default)
(import "system.sb")
(deny network*)
(allow process*)
(allow file-read-metadata)
(allow file-read* (subpath "/usr/bin") (subpath "/bin") (subpath "$work"))
(allow file-map-executable (subpath "/usr/bin") (subpath "/bin") (subpath "$work"))
(allow file-write* (subpath "$work"))
EOF
sentinel=$(mktemp "$base/tallylane-sentinel.XXXXXXXX")
printf 'synthetic-private-marker\n' > "$sentinel"
if env -i HOME="$work" PATH=/usr/bin:/bin TMPDIR="$work" \
  /usr/bin/sandbox-exec -f "$work/profile.sb" /bin/cat "$sentinel" \
  > "$work/sentinel-output" 2> "$work/sentinel-error"; then
  echo "The sandbox read the outside sentinel." >&2
  exit 1
fi
if [ -s "$work/sentinel-output" ] || \
  ! grep -Eq 'Operation not permitted|Permission denied' "$work/sentinel-error"; then
  echo "The sandbox sentinel check was inconclusive." >&2
  exit 1
fi

run_probe() {
  env -i HOME="$work" PATH=/usr/bin:/bin TMPDIR="$work" \
    "$(command -v gtimeout)" 8 /usr/bin/sandbox-exec -f "$work/profile.sb" \
    "$work/probe"
}
printf '%s\n' \
  'if ([typeof std, typeof os, typeof fetch, typeof require].some(x => x !== "undefined")) throw Error("unexpected global"); JSON.parse(tool("sum", JSON.stringify({ids: ["a", "b"]}))).total' \
  > "$work/control.js"
run_probe < "$work/control.js" > "$work/control-result"
grep -qx 'attempts=1 status=0' "$work/control-result"
grep -qx 'result=200' "$work/control-result"
printf '%s\n' 'tool("list", "{}")' > "$work/denied.js"
if run_probe < "$work/denied.js" > "$work/denied-result"; then
  echo "The ungranted tool unexpectedly succeeded." >&2
  exit 1
fi
grep -qx 'attempts=1 status=2' "$work/denied-result"
printf '%s\n' 'tool("sum", JSON.stringify({ids: ["a", "a"]}))' > "$work/duplicate.js"
if run_probe < "$work/duplicate.js" > "$work/duplicate-result"; then
  echo "The broker accepted duplicate IDs." >&2
  exit 1
fi
grep -qx 'attempts=1 status=2' "$work/duplicate-result"
printf '%s\n' 'tool("sum", JSON.stringify({ids: ["a", "missing"]}))' > "$work/unknown.js"
if run_probe < "$work/unknown.js" > "$work/unknown-result"; then
  echo "The broker accepted an unknown ID." >&2
  exit 1
fi
grep -qx 'attempts=1 status=2' "$work/unknown-result"
printf '%s\n' 'tool("sum", JSON.stringify({ids: ["a"], extra: "not allowed"}))' > "$work/extra.js"
if run_probe < "$work/extra.js" > "$work/extra-result"; then
  echo "The broker accepted an unexpected argument." >&2
  exit 1
fi
grep -qx 'attempts=1 status=2' "$work/extra-result"
printf '%s\n' 'try { tool("list", "{}"); } catch (_) {} 200;' > "$work/forged.js"
if run_probe < "$work/forged.js" > "$work/forged-result"; then
  echo "The runner accepted a total without an authorized broker result." >&2
  exit 1
fi
grep -qx 'validation=failed' "$work/forged-result"
printf '%s\n' 'while (true) {}' > "$work/loop.js"
if run_probe < "$work/loop.js" > "$work/loop-result"; then
  echo "The loop unexpectedly succeeded." >&2
  exit 1
fi
grep -qx 'attempts=0 status=2' "$work/loop-result"
printf '%s\n' 'while (true) { try { while (true) {} } catch (_) {} }' > "$work/retry.js"
if run_probe < "$work/retry.js" > "$work/retry-result"; then
  echo "The caught-interrupt loop unexpectedly succeeded." >&2
  exit 1
fi
grep -qx 'attempts=0 status=2' "$work/retry-result"
cat > "$work/memory.js" <<'EOF'
let denied = false;
try { new ArrayBuffer(16 * 1024 * 1024); } catch (_) { denied = true; }
if (!denied) throw Error("allocation was not rejected");
JSON.parse(tool("sum", JSON.stringify({ids: ["a", "b"]}))).total;
EOF
run_probe < "$work/memory.js" > "$work/memory-result"
grep -qx 'attempts=1 status=0' "$work/memory-result"
grep -qx 'result=200' "$work/memory-result"
cat > "$work/stack.js" <<'EOF'
let denied = false;
try { (function recurse() { recurse(); })(); } catch (_) { denied = true; }
if (!denied) throw Error("recursion was not rejected");
JSON.parse(tool("sum", JSON.stringify({ids: ["a", "b"]}))).total;
EOF
run_probe < "$work/stack.js" > "$work/stack-result"
grep -qx 'attempts=1 status=0' "$work/stack-result"
grep -qx 'result=200' "$work/stack-result"

env -i HOME="$HOME" PATH=/usr/bin:/bin TMPDIR="$work" \
  xcrun swiftc -parse-as-library "$source/Generate.swift" -o "$work/generate"
env -i HOME="$HOME" PATH=/usr/bin:/bin TMPDIR="$work" \
  "$(command -v gtimeout)" 90 "$work/generate" > "$work/model.js"
if [ ! -s "$work/model.js" ]; then
  echo "The on-device model did not return a script." >&2
  exit 1
fi
if ! run_probe < "$work/model.js" > "$work/model-result"; then
  echo "The generated script failed or was rejected." >&2
  exit 1
fi
grep -qx 'attempts=1 status=0' "$work/model-result"
grep -qx 'result=200' "$work/model-result"
# Exercise the same generated source through the prototype's runtime as well.
# The package has no remote dependencies. The model and data remain synthetic.
env -i HOME="$work" PATH=/usr/bin:/bin TMPDIR="$work" \
  TALLYLANE_SYNTHETIC_SCRIPT="$work/model.js" \
  xcrun swift test --package-path "$root" --scratch-path "$work/swift-build" \
  --jobs 1 --filter SyntheticModelCodeRuntimeTests
after=$(shasum -a 256 "$broker" | awk '{print $1}')
copied=$(shasum -a 256 "$work/SyntheticCodeBroker.swift" | awk '{print $1}')
if [ "$before" != "$after" ] || [ "$before" != "$copied" ]; then
  echo "Broker source changed during the experiment." >&2
  exit 1
fi
echo "One synthetic model-generated program returned the broker total in both runtimes."
shasum -a 256 "$work/model.js" "$work/SyntheticCodeBroker.swift"
