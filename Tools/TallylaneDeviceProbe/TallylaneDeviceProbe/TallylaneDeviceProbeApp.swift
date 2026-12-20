//
//  TallylaneDeviceProbeApp.swift
//  TallylaneDeviceProbe
//
//  Created by Lê Thành Trung on 6/12/26.
//

import SwiftUI

#if os(iOS)
  import BackgroundTasks
  import UIKit
#endif

#if !DEBUG
  #error("TallylaneDeviceProbe is a diagnostic project and must not be built for release.")
#endif

@main
struct TallylaneDeviceProbeApp: App {
  #if os(iOS)
    @UIApplicationDelegateAdaptor(ProbeAppDelegate.self) private var appDelegate
  #endif

  var body: some Scene {
    WindowGroup {
      ContentView()
    }
  }
}

#if os(iOS) && DEBUG
  /// Registration alone submits no work.
  ///
  /// A user action is required to schedule.
  final class ProbeAppDelegate: NSObject, UIApplicationDelegate {
    static let taskIdentifier = ProbeSystemScheduler.identifier
    private(set) var registrationSucceeded = false

    func application(
      _ application: UIApplication,
      didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
      registrationSucceeded = BGTaskScheduler.shared.register(
        forTaskWithIdentifier: Self.taskIdentifier, using: nil
      ) { task in
        ProbeSystemTaskHandler.handle(task)
      }
      return true
    }
  }
#endif
