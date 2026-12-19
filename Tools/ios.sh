#!/usr/bin/env bash
# Build and test the iOS app with host-friendly defaults.
#
# Xcode's agent tools stay light because they reuse one warm build session, a
# stable DerivedData path and the compilation cache. A raw `xcodebuild` call
# from an agent loses that: it compiles with one job per core, may start from a
# cold DerivedData directory, rebuilds for every test run, and several agents
# can build at once. This wrapper keeps the light behaviour outside Xcode.
set -euo pipefail

root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"

project=apps/ios/Tallylane.xcodeproj
scheme=Tallylane
derived=DerivedData/iPhone
destination='platform=iOS Simulator,name=Tallylane Verify iPhone 20261206'
jobs=${TALLYLANE_XCODE_JOBS:-1}
lock_timeout=${TALLYLANE_XCODE_LOCK_TIMEOUT:-1800}

git_common=$(git rev-parse --git-common-dir)
lock_dir=$git_common/tallylane-ios-build.lock

# Simulator state to restore on exit; empty udid means "nothing to do".
test_udid=
test_was_booted=1
test_keep_booted=0

usage() {
  cat <<'USAGE'
usage: Tools/ios.sh <command> [options]

Commands:
  build [--force] [--release] [--jobs N] [--device NAME]
      Build tests without running them (build-for-testing). Skips when no
      build-affecting file changed, unless --force.
      With --release, build the unsigned Release simulator app without tests.
  build --physical-device ID --bundle-id ID [--jobs N]
      Build a signed Debug app under an isolated QA bundle ID for a paired device.
  test (--only-testing ID... | --all) [--jobs N] [--device NAME] [--keep-booted]
      Run already-built tests (test-without-building). Builds first when no
      xctestrun exists. The simulator is shut down afterwards unless it was
      already booted or --keep-booted is given.
  status
      Show the shared build lock, DerivedData size, simulators and xctestrun.
  cleanup [--derived-data] [--yes]
      Shut down the Tallylane Verify simulators; with --derived-data --yes
      also delete DerivedData/iPhone.

Environment:
  TALLYLANE_XCODE_JOBS          compile jobs (default 1)
  TALLYLANE_XCODE_LOCK_TIMEOUT seconds to wait for another build (default 1800)
USAGE
}

die() { printf 'ios.sh: %s\n' "$*" >&2; exit 1; }

require_tool() {
  command -v "$1" >/dev/null 2>&1 || die "missing '$1' ($2)"
}

release_lock() {
  if [ -d "$lock_dir" ] && [ "$(cat "$lock_dir/pid" 2>/dev/null)" = "$$" ]; then
    rm -rf -- "$lock_dir"
  fi
}

acquire_lock() {
  local waited=0 owner
  mkdir -p -- "$(dirname -- "$lock_dir")"
  while ! mkdir -- "$lock_dir" 2>/dev/null; do
    owner=$(cat "$lock_dir/pid" 2>/dev/null || true)
    if [ -n "$owner" ] && ! kill -0 "$owner" 2>/dev/null; then
      rm -rf -- "$lock_dir"
      continue
    fi
    [ "$waited" -ge "$lock_timeout" ] &&
      die "build lock held for ${lock_timeout}s; remove $lock_dir if stale"
    if [ "$waited" -eq 0 ]; then
      printf 'ios.sh: waiting for another build (pid %s)...\n' "${owner:-unknown}" >&2
    fi
    sleep 5
    waited=$((waited + 5))
  done
  printf '%s\n' "$$" >"$lock_dir/pid"
  trap release_lock EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
}

latest_xctestrun() {
  local file stamp
  find "$derived/Build/Products" -maxdepth 1 -name '*.xctestrun' -print 2>/dev/null |
    while IFS= read -r file; do
      stamp=$(stat -f '%m' "$file" 2>/dev/null || printf '0')
      printf '%s %s\n' "$stamp" "$file"
    done |
    sort -rn |
    head -1 |
    cut -d' ' -f2- || true
}

has_products() {
  [ -n "$(latest_xctestrun)" ]
}

# Print changed paths that can affect the Xcode build. Documentation-only
# changes and unrelated research directories produce no output.
build_inputs() {
  {
    git diff --name-only HEAD -- 2>/dev/null || true
    git ls-files --others --exclude-standard 2>/dev/null || true
  } |
    sort -u |
    while IFS= read -r path; do
      case "$path" in
        DerivedData/*) continue ;;
        apps/ios/Tallylane/* | apps/ios/TallylaneTests/* | apps/ios/TallylaneUITests/* | apps/ios/Fixtures/*) printf '%s\n' "$path" ;;
        apps/ios/Tallylane.xcodeproj/* | apps/ios/Package.swift | apps/ios/Package.resolved) printf '%s\n' "$path" ;;
        *.swift) printf '%s\n' "$path" ;;
      esac
    done
}

cmd_build() {
  local force=0 configuration=Debug action=build-for-testing physical_device='' bundle_id=''
  local -a signing=(CODE_SIGNING_ALLOWED=NO)
  while [ $# -gt 0 ]; do
    case "$1" in
      --force) force=1 ;;
      --release) force=1; configuration=Release; action=build ;;
      --jobs) jobs=${2:?--jobs needs a number}; shift ;;
      --device) destination="platform=iOS Simulator,name=${2:?--device needs a name}"; shift ;;
      --physical-device) physical_device=${2:?--physical-device needs an identifier}; shift ;;
      --bundle-id) bundle_id=${2:?--bundle-id needs an identifier}; shift ;;
      *) die "unknown build option: $1" ;;
    esac
    shift
  done

  if [ -n "$physical_device" ]; then
    [ "$configuration" = Debug ] || die "physical builds use Debug"
    case "$bundle_id" in
      dev.xirothedev.tallylane.*) ;;
      *) die "physical builds require a separate dev.xirothedev.tallylane.* QA bundle ID" ;;
    esac
    force=1
    action=build
    destination="platform=iOS,id=$physical_device"
    signing=(-allowProvisioningUpdates "PRODUCT_BUNDLE_IDENTIFIER=$bundle_id")
  elif [ -n "$bundle_id" ]; then
    die "--bundle-id requires --physical-device"
  fi

  if [ "$force" -eq 0 ] && has_products && [ -z "$(build_inputs)" ]; then
    printf 'ios.sh: no build-affecting changes; reusing %s (use --force to rebuild)\n' "$derived"
    return 0
  fi

  acquire_lock
  printf 'ios.sh: %s (%s, jobs=%s)\n' "$action" "$configuration" "$jobs"
  xcodebuild -project "$project" -scheme "$scheme" -configuration "$configuration" \
    -destination "$destination" -destination-timeout 60 \
    -derivedDataPath "$derived" -jobs "$jobs" \
    -parallel-testing-enabled NO "${signing[@]}" \
    -quiet "$action"
}

finish_test() {
  if [ -n "$test_udid" ] && [ "$test_was_booted" -eq 0 ] && [ "$test_keep_booted" -eq 0 ]; then
    xcrun simctl shutdown "$test_udid" >/dev/null 2>&1 || true
  fi
}

cmd_test() {
  local -a only=()
  local all=0 id line sim_name xctestrun
  while [ $# -gt 0 ]; do
    case "$1" in
      --only-testing) only+=("${2:?--only-testing needs an identifier}"); shift ;;
      --all) all=1 ;;
      --keep-booted) test_keep_booted=1 ;;
      --jobs) jobs=${2:?--jobs needs a number}; shift ;;
      --device) destination="platform=iOS Simulator,name=${2:?--device needs a name}"; shift ;;
      *) die "unknown test option: $1" ;;
    esac
    shift
  done

  if [ "$all" -eq 1 ] && [ "${#only[@]}" -gt 0 ]; then
    die "pass either --all or --only-testing, not both"
  fi
  if [ "$all" -eq 0 ] && [ "${#only[@]}" -eq 0 ]; then
    die "pass --only-testing <identifier> (repeatable) or --all"
  fi

  xctestrun=$(latest_xctestrun)
  if [ -z "$xctestrun" ]; then
    printf 'ios.sh: no xctestrun yet, building first\n'
    cmd_build
    xctestrun=$(latest_xctestrun)
    [ -n "$xctestrun" ] || die "build produced no xctestrun"
  fi

  acquire_lock

  sim_name=$(printf '%s' "$destination" | sed -n 's/.*name=//p')
  line=$(xcrun simctl list devices | grep -F "$sim_name (" | head -1 || true)
  [ -n "$line" ] || die "simulator '$sim_name' not found"
  test_udid=$(printf '%s' "$line" |
    grep -oE '[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}' | head -1)
  if grep '(Booted)' <<<"$line" >/dev/null; then
    test_was_booted=1
  else
    test_was_booted=0
    xcrun simctl bootstatus "$test_udid" -b
  fi

  trap 'finish_test; release_lock' EXIT

  local -a args=(-xctestrun "$xctestrun" -destination "$destination"
    -destination-timeout 60 -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO
    -resultBundlePath "$derived/Logs/Test/$(date +%Y%m%d-%H%M%S).xcresult")
  mkdir -p -- "$derived/Logs/Test"
  if [ "$all" -eq 0 ]; then
    for id in "${only[@]}"; do
      args+=(-only-testing:"$id")
    done
  fi
  printf 'ios.sh: test-without-building (%s)\n' "$(basename "$xctestrun")"
  xcodebuild test-without-building "${args[@]}"
}

cmd_status() {
  if [ -d "$lock_dir" ]; then
    printf 'build lock: held by pid %s\n' "$(cat "$lock_dir/pid" 2>/dev/null || printf '?')"
  else
    printf 'build lock: free\n'
  fi
  if [ -d "$derived" ]; then
    printf 'DerivedData: %s (%s)\n' "$(du -sh "$derived" | awk '{print $1}')" "$derived"
  else
    printf 'DerivedData: missing (%s)\n' "$derived"
  fi
  printf 'xctestrun: %s\n' "$(latest_xctestrun)"
  xcrun simctl list devices | grep -F 'Tallylane Verify' || true
}

cmd_cleanup() {
  local remove_derived=0 yes=0 name
  while [ $# -gt 0 ]; do
    case "$1" in
      --derived-data) remove_derived=1 ;;
      --yes) yes=1 ;;
      *) die "unknown cleanup option: $1" ;;
    esac
    shift
  done
  for name in 'Tallylane Verify iPhone 20261206' 'Tallylane Verify iPad 20261206'; do
    if xcrun simctl list devices | grep -F "$name (" | grep '(Booted)' >/dev/null; then
      xcrun simctl shutdown "$name" >/dev/null 2>&1 || true
      printf 'shut down %s\n' "$name"
    fi
  done
  if [ "$remove_derived" -eq 1 ]; then
    [ "$yes" -eq 1 ] || die "--derived-data deletes $derived; pass --yes to confirm"
    rm -rf -- "$derived"
    printf 'removed %s\n' "$derived"
  fi
}

case "${1:-}" in
  -h | --help | help | '')
    usage
    exit 0
    ;;
esac

require_tool xcodebuild "install Xcode"
require_tool xcrun "install Xcode"
require_tool git "install Xcode command line tools"

case "$1" in
  build) shift; cmd_build "$@" ;;
  test) shift; cmd_test "$@" ;;
  status) shift; cmd_status "$@" ;;
  cleanup) shift; cmd_cleanup "$@" ;;
  *)
    usage >&2
    exit 2
    ;;
esac
