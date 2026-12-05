#!/bin/sh
set -eu

# Run only the portable package and source-catalog checks, not iOS app tests.
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
image='swift:6.3.2-noble@sha256:c4336909a71b2e69b884f4078cdf98c0cd081911632cb349ef72abc4cbed69fc'

docker run --rm --pull=never --network none --read-only --cpus 2 --memory 4g \
  --pids-limit 256 --cap-drop ALL --security-opt no-new-privileges \
  --user "$(id -u):$(id -g)" --tmpfs /tmp:rw,exec,nosuid,size=2g,mode=1777 \
  -e HOME=/tmp \
  -v "$root/Package.swift:/workspace/Package.swift:ro" \
  -v "$root/Tallylane/Prototype:/workspace/Tallylane/Prototype:ro" \
  -v "$root/TallylaneTests:/workspace/TallylaneTests:ro" \
  -v "$root/Tools/PortableChecks:/workspace/Tools/PortableChecks:ro" \
  -v "$root/Tallylane/Resources/Localizable.xcstrings:/workspace/Tallylane/Resources/Localizable.xcstrings:ro" \
  -w /workspace "$image" sh -c '
    swift test --scratch-path /tmp/prototype-build --jobs 1 &&
    swift test --package-path Tools/PortableChecks --scratch-path /tmp/catalog-build --jobs 1
  '
