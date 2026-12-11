#!/bin/sh
set -eu

# Run only the portable package and source-catalog checks, not iOS app tests.
root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
# shellcheck disable=SC1091 # dynamic path to the shared image pins
. "$root/Tools/ci-images.env"
cache="${XDG_CACHE_HOME:-$HOME/.cache}/tallylane"
mkdir -p "$cache/prototype-build" "$cache/catalog-build" "$cache/swiftpm-cache"

docker image inspect "$SWIFT_IMAGE" >/dev/null 2>&1 || docker pull "$SWIFT_IMAGE"

docker run --rm --pull=never --network none --read-only --cpus 2 --memory 4g \
  --pids-limit 256 --cap-drop ALL --security-opt no-new-privileges \
  --user "$(id -u):$(id -g)" --tmpfs /tmp:rw,exec,nosuid,size=2g,mode=1777 \
  -e HOME=/tmp \
  -v "$root/apps/ios/Package.swift:/workspace/Package.swift:ro" \
  -v "$root/apps/ios/Tallylane/Prototype:/workspace/Tallylane/Prototype:ro" \
  -v "$root/apps/ios/Packages/CodeModeBridge:/workspace/Packages/CodeModeBridge:ro" \
  -v "$root/apps/ios/Vendor/QuickJS:/workspace/Vendor/QuickJS:ro" \
  -v "$root/apps/ios/TallylaneTests:/workspace/TallylaneTests:ro" \
  -v "$root/Tools/PortableChecks:/workspace/Tools/PortableChecks:ro" \
  -v "$root/apps/ios/Tallylane/Resources/Localizable.xcstrings:/workspace/Tallylane/Resources/Localizable.xcstrings:ro" \
  -v "$root/apps/ios/Fixtures/Notifications:/workspace/Fixtures/Notifications:ro" \
  -v "$cache/prototype-build:/cache/prototype-build" \
  -v "$cache/catalog-build:/cache/catalog-build" \
  -v "$cache/swiftpm-cache:/cache/swiftpm-cache" \
  -w /workspace "$SWIFT_IMAGE" sh -c '
    swift test --scratch-path /cache/prototype-build --cache-path /cache/swiftpm-cache --jobs 1 &&
    swift test -c release --filter SyntheticCodeReleaseTests --scratch-path /cache/prototype-build --cache-path /cache/swiftpm-cache --jobs 1 &&
    swift test --package-path Tools/PortableChecks --scratch-path /cache/catalog-build --cache-path /cache/swiftpm-cache --jobs 1
  '
