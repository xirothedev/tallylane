// swift-tools-version: 6.0
import PackageDescription

// A source-level tooling experiment, not a dependency of the iOS app.
let package = Package(
  name: "PortableChecks",
  targets: [
    .testTarget(name: "PortableChecksTests")
  ]
)
