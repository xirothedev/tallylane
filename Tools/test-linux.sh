#!/bin/sh
set -eu

# Run only the portable package and source-catalog checks, not iOS app tests.
root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
image='swift:6.4.3-noble@sha256:2bc2056cd84d930f86b8a292858f7696b0e469e95d06cd74f4a542666dd32222'
cache="${XDG_CACHE_HOME:-$HOME/.cache}/tallylane"
mkdir -p "$cache/prototype-build" "$cache/catalog-build" "$cache/swiftpm-cache"

docker run --rm --pull=never --network none --read-only --cpus 2 --memory 4g \
  --pids-limit 256 --cap-drop ALL --security-opt no-new-privileges \
  --user "$(id -u):$(id -g)" --tmpfs /tmp:rw,exec,nosuid,size=2g,mode=1777 \
  -e HOME=/tmp \
  -v "$root/Package.swift:/workspace/Package.swift:ro" \
  -v "$root/Tallylane/Prototype:/workspace/Tallylane/Prototype:ro" \
  -v "$root/TallylaneTests:/workspace/TallylaneTests:ro" \
  -v "$root/Tools/PortableChecks:/workspace/Tools/PortableChecks:ro" \
  -v "$root/Tallylane/Resources/Localizable.xcstrings:/workspace/Tallylane/Resources/Localizable.xcstrings:ro" \
  -v "$cache/prototype-build:/cache/prototype-build" \
  -v "$cache/catalog-build:/cache/catalog-build" \
  -v "$cache/swiftpm-cache:/cache/swiftpm-cache" \
  -w /workspace "$image" sh -c '
    swift test --scratch-path /cache/prototype-build --cache-path /cache/swiftpm-cache --jobs 1 &&
    swift test --package-path Tools/PortableChecks --scratch-path /cache/catalog-build --cache-path /cache/swiftpm-cache --jobs 1
  '
