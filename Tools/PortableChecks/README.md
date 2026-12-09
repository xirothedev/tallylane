# Portable checks pilot

This standalone Swift package tests the source localization catalog on Linux and
macOS. It is a tooling experiment, not an app target or financial domain module.
It does not test Xcode's compiled resources, SwiftUI, an iOS simulator, or a
physical device. The existing app localization and UI tests remain necessary.

The check handles the catalog's current simple `stringUnit` entries. If the
catalog gains plural or device variations, extend this check deliberately rather
than treating a decoding failure as evidence that the compiled app is broken.

From the repository root on macOS:

```sh
swift test --package-path Tools/PortableChecks --jobs 1
```

On a trusted Linux machine with Docker, from a checkout containing the source
catalog and this package:

```sh
image='swift:6.4.3-noble@sha256:2bc2056cd84d930f86b8a292858f7696b0e469e95d06cd74f4a542666dd32222'
docker pull "$image"
docker run --rm --network none --read-only --cpus 2 --memory 4g \
  --pids-limit 256 --cap-drop ALL --security-opt no-new-privileges \
  --user "$(id -u):$(id -g)" --tmpfs /tmp:rw,exec,nosuid,size=2g,mode=1777 \
  -e HOME=/tmp \
  -v "$PWD/Tools/PortableChecks:/workspace/Tools/PortableChecks:ro" \
  -v "$PWD/Tallylane/Resources/Localizable.xcstrings:/workspace/Tallylane/Resources/Localizable.xcstrings:ro" \
  -w /workspace "$image" \
  swift test --package-path Tools/PortableChecks --scratch-path /tmp/swift-build --jobs 1
```

The image digest was observed when pulling the official Swift image on
2026-12-04; review updates before changing it. Only the package and catalog are
mounted, not the rest of the checkout. Use synthetic or reviewed data only. A container is not
a sufficient security boundary for executing untrusted pull requests on a
self-hosted machine with access to sensitive services. This pilot does not
install or register a CI runner, and does not transfer signing keys or secrets.
