// swift-tools-version: 6.4
import PackageDescription

// The shared package contains prototype state and the personal work model. The app supplies durable storage.
let package = Package(
  name: "TallylanePrototype",
  platforms: [.iOS(.v18), .macOS(.v14)],
  products: [
    .library(name: "TallylanePrototype", targets: ["TallylanePrototype"])
  ],
  targets: [
    .target(
      name: "QuickJSCore", path: "Vendor/QuickJS", exclude: ["README.md"],
      sources: ["quickjs.c", "dtoa.c", "cutils.c", "libregexp.c", "libunicode.c"],
      resources: [.copy("LICENSE"), .copy("LICENSE-UNICODE.txt")],
      publicHeadersPath: "include",
      cSettings: [
        .define("_GNU_SOURCE"), .define("CONFIG_VERSION", to: "\"2026-06-04\""),
        // Vendored upstream C: its warnings are not ours to fix.
        .unsafeFlags(["-w"]),
      ],
      linkerSettings: [.linkedLibrary("m", .when(platforms: [.linux]))]
    ),
    .target(
      name: "CodeModeBridge", dependencies: ["QuickJSCore"], path: "Packages/CodeModeBridge",
      publicHeadersPath: "include",
      cSettings: [.define("TALLYLANE_SYNTHETIC_CODE_MODE", .when(configuration: .debug))]
    ),
    .target(
      name: "TallylanePrototype", dependencies: ["CodeModeBridge"], path: "Tallylane/Prototype"),
    .testTarget(
      name: "TallylanePrototypeTests",
      dependencies: ["TallylanePrototype", "CodeModeBridge"],
      path: "TallylaneTests",
      exclude: [
        "ChatComposerMarkedTextPolicyTests.swift",
        "ConnectorClientTests.swift",
        "FoundationModelsAvailabilityTests.swift",
        "ChatComposerSyncTests.swift",
        "LocalizationTests.swift",
        "PersonalWorkDatabaseTests.swift",
        "RedactionKitTests.swift",
        "SidebarSelectionTests.swift",
        "SyntheticManualEntryTests.swift",
        "SyntheticManualEntryTests+Completion.swift",
        "SyntheticManualEntryTests+Drafts.swift",
        "SyntheticManualEntryTests+Duplicates.swift",
        "SyntheticManualEntryTests+Overwrite.swift",
        "SyntheticManualEntryTests+Photos.swift",
        "SyntheticManualEntryTests+Preview.swift",
      ]
    ),
  ]
)
