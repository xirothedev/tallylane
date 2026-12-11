// swift-tools-version: 6.0
import PackageDescription

// The prototype is synthetic, session-only UI state, not the financial domain layer.
let package = Package(
  name: "TallylanePrototype",
  platforms: [.iOS("27.0"), .macOS(.v14)],
  products: [
    .library(name: "TallylanePrototype", targets: ["TallylanePrototype"])
  ],
  targets: [
    .target(name: "TallylanePrototype", path: "Tallylane/Prototype"),
    .testTarget(
      name: "TallylanePrototypeTests",
      dependencies: ["TallylanePrototype"],
      path: "TallylaneTests",
      exclude: [
        "ChatComposerMarkedTextPolicyTests.swift",
        "ChatComposerSyncTests.swift",
        "LocalizationTests.swift",
        "SidebarSelectionTests.swift",
        "SyntheticManualEntryTests.swift",
      ]
    ),
  ]
)
