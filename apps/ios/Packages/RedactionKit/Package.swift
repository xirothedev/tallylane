// swift-tools-version:6.0
import PackageDescription

let package = Package(
  name: "RedactionKit",
  platforms: [.iOS(.v15), .macOS(.v12)],
  products: [.library(name: "RedactionKit", targets: ["RedactionKit"])],
  dependencies: [.package(url: "https://github.com/newmean-ai/pii", from: "1.7.0")],
  targets: [
    .target(
      name: "RedactionKit",
      dependencies: [.product(name: "NewmeanPII", package: "pii")]
    ),
    .testTarget(name: "RedactionKitTests", dependencies: ["RedactionKit"]),
  ]
)
