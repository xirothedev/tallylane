// swift-tools-version: 6.0
import PackageDescription

// Portable tests compile the same logic used by the diagnostic Xcode target.
// Apple integration is deliberately excluded from this package.
let package = Package(
  name: "TallylaneDeviceProbe",
  products: [
    .library(name: "TallylaneDeviceProbe", targets: ["TallylaneDeviceProbe"]),
    .executable(name: "ProbeCrashHarness", targets: ["ProbeCrashHarness"]),
  ],
  dependencies: [
    .package(url: "https://github.com/groue/GRDB.swift.git", exact: "7.12.1")
  ],
  targets: [
    .target(
      name: "TallylaneDeviceProbe",
      dependencies: [.product(name: "GRDB", package: "GRDB.swift")],
      path: "TallylaneDeviceProbe",
      exclude: [
        "Assets.xcassets", "ContentView.swift", "Info.plist", "en.lproj", "vi.lproj",
        "ProbeBackgroundContext.swift", "ProbeClaimRegistry.swift",
        "ProbeNotificationIntent.swift", "ProbeProtectedStore.swift", "ProbeRegistry.swift",
        "ProbeRunLocation.swift", "ProbeSnapshot.swift",
        "ProbeSystemScheduler.swift", "ProbeSystemTaskHandler.swift",
        "TallylaneDeviceProbeApp.swift",
      ],
      sources: [
        "ProbeCompletionGate.swift", "ProbeCoordinator.swift", "ProbeNotificationCapture.swift",
        "ProbeOneShotCoordinator.swift", "ProbeRunExecutor.swift",
        "ProbeRunInventory.swift", "ProbeSchedulingPolicy.swift", "ProbeStore.swift",
        "ProbeSubmissionLedger.swift", "ProbeTaskSession.swift",
      ]
    ),
    .testTarget(
      name: "TallylaneDeviceProbeTests",
      dependencies: ["TallylaneDeviceProbe", .product(name: "GRDB", package: "GRDB.swift")],
      path: "TallylaneDeviceProbeTests"
    ),
    .executableTarget(
      name: "ProbeCrashHarness",
      dependencies: ["TallylaneDeviceProbe", .product(name: "GRDB", package: "GRDB.swift")],
      path: "CrashHarness"
    ),
  ]
)
