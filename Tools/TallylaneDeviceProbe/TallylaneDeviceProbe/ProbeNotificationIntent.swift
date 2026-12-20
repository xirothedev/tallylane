#if os(iOS) && DEBUG
  import AppIntents

  /// Disabled entry point.
  ///
  /// It accepts no notification payload and records nothing. Real capture requires a new, explicit
  /// design and permission for the data involved; there is no flag or parameter that enables it.
  struct RecordNotificationIntent: AppIntent {
    enum CaptureError: Error { case unavailable }

    static let title: LocalizedStringResource = "probe.intent.title"
    static let description = IntentDescription("probe.intent.description")
    static let openAppWhenRun = false

    func perform() async throws -> IntentResultContainer<Never, Never, Never, IntentDialog> {
      throw CaptureError.unavailable
    }
  }
#endif
