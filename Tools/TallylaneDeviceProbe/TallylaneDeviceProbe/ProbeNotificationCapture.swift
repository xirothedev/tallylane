#if os(iOS) && DEBUG
  import AppIntents
  import Foundation

  /// The channel a capture came through.
  nonisolated enum ProbeChannel: String, AppEnum {
    case notification
    case message
    case email
    case wallet

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Channel")
    static let caseDisplayRepresentations: [ProbeChannel: DisplayRepresentation] = [
      .notification: "Notification",
      .message: "Message",
      .email: "Email",
      .wallet: "Wallet",
    ]
  }

  /// The financial app a capture came from. Extend as the pilot grows.
  nonisolated enum ProbeBank: String, AppEnum {
    case mb
    case techcombank
    case vietcombank
    case timo
    case momo
    case other

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Bank")
    static let caseDisplayRepresentations: [ProbeBank: DisplayRepresentation] = [
      .mb: "MB Bank",
      .techcombank: "Techcombank",
      .vietcombank: "Vietcombank",
      .timo: "Timo",
      .momo: "MoMo",
      .other: "Other",
    ]
  }

  /// Bank apps push one-time codes and passwords through the same channel as balance
  /// changes. This is a deny-list heuristic, not a guarantee: the full filter belongs on
  /// the server or ledger side, and a notification that never leaves the device is safer.
  nonisolated enum SensitiveText {
    static let markers = [
      "otp", "mã xác thực", "ma xac thuc", "mã xác nhận", "ma xac nhan", "mã xác minh",
      "ma xac minh", "mã kích hoạt", "ma kich hoat", "mã bảo mật", "ma bao mat", "mã đăng nhập",
      "ma dang nhap", "mật khẩu", "mat khau", "mật mã", "mat ma", "nhập mã", "nhap ma",
      "verification code", "one-time", "passcode", "password",
    ]

    static func containsCode(_ text: String) -> Bool {
      let folded = text.lowercased()
      return markers.contains { folded.contains($0) }
    }
  }

  /// One notification or message forwarded by a user-configured Shortcuts automation.
  ///
  /// This is the only probe surface that may hold real notification text, and only for
  /// the bank-capture verification pilot. It is never written to ProbeStore, synced, or
  /// committed; the probe UI deletes all captures.
  nonisolated struct ProbeNotificationCapture: Codable, Sendable, Equatable {
    let id: UUID
    let recordedAt: Date
    let receivedAt: Date
    let channel: String
    let bank: String?
    let bundleIdentifier: String?
    let appName: String?
    let title: String
    let subtitle: String?
    let body: String
    let sender: String?
    let recipients: String?
    /// Non-nil when the payload was withheld, for example a one-time code.
    let skipped: String?
  }

  /// Serialized JSONL storage for forwarded notifications.
  ///
  /// The directory uses Class C protection and is excluded from backup. Appending is
  /// serialized in one process; it is not a cross-process guarantee. Timestamps keep
  /// whole-second precision. The log is read only to redact a sample before it is added
  /// to the repository.
  actor ProbeNotificationLog {
    enum LogError: Error { case unavailable }

    static let shared = ProbeNotificationLog()

    private let directoryName = "TallylaneNotificationCapture"
    private let fileName = "captures.jsonl"
    private let protection = FileProtectionType.completeUntilFirstUserAuthentication

    func append(_ capture: ProbeNotificationCapture, in base: URL) throws {
      let data = try encode(capture)
      let directory = try prepare(in: base)
      let file = directory.appendingPathComponent(fileName, isDirectory: false)
      let existing = (try? Data(contentsOf: file)) ?? Data()
      var updated = existing
      updated.append(data)
      updated.append(0x0A)
      try updated.write(
        to: file,
        options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
      try excludeFromBackup(file)
    }

    func readAll(in base: URL) throws -> [ProbeNotificationCapture] {
      let file = base.appendingPathComponent(directoryName, isDirectory: true)
        .appendingPathComponent(fileName, isDirectory: false)
      guard FileManager.default.fileExists(atPath: file.path) else { return [] }
      let data = try Data(contentsOf: file)
      return try data.split(separator: 0x0A).map { line in
        try decode(Data(line))
      }
    }

    func deleteAll(in base: URL) throws {
      let directory = base.appendingPathComponent(directoryName, isDirectory: true)
      guard FileManager.default.fileExists(atPath: directory.path) else { return }
      try FileManager.default.removeItem(at: directory)
    }

    private func prepare(in base: URL) throws -> URL {
      do {
        let directory = base.appendingPathComponent(directoryName, isDirectory: true)
        if !FileManager.default.fileExists(atPath: directory.path) {
          try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: false,
            attributes: [.protectionKey: protection])
          try excludeFromBackup(directory)
        }
        return directory
      } catch {
        throw LogError.unavailable
      }
    }

    private func excludeFromBackup(_ url: URL) throws {
      var target = url
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try target.setResourceValues(values)
    }

    private func encode(_ capture: ProbeNotificationCapture) throws -> Data {
      let encoder = JSONEncoder()
      encoder.dateEncodingStrategy = .iso8601
      encoder.outputFormatting = [.sortedKeys]
      return try encoder.encode(capture)
    }

    private func decode(_ data: Data) throws -> ProbeNotificationCapture {
      let decoder = JSONDecoder()
      decoder.dateDecodingStrategy = .iso8601
      return try decoder.decode(ProbeNotificationCapture.self, from: data)
    }
  }

  /// Receives a forwarded notification from a Shortcuts automation.
  struct RecordNotificationIntent: AppIntent {
    static let title: LocalizedStringResource = "Record Notification"
    static let description = IntentDescription(
      "Stores a notification forwarded by a Shortcuts automation so capture can be verified.")
    static let openAppWhenRun = false

    @Parameter(title: "Title") var title: String
    @Parameter(title: "Subtitle") var subtitle: String?
    @Parameter(title: "Body") var body: String
    @Parameter(title: "Received At") var receivedAt: Date?
    @Parameter(title: "Bundle Identifier") var bundleIdentifier: String?
    @Parameter(title: "App Name") var appName: String?
    @Parameter(title: "Sender") var sender: String?
    @Parameter(title: "Recipients") var recipients: String?
    @Parameter(title: "Channel", default: ProbeChannel.notification) var channel: ProbeChannel
    @Parameter(title: "Bank", default: ProbeBank.other) var bank: ProbeBank

    init() {}

    init(bank: ProbeBank) {
      self.bank = bank
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
      let base = try FileManager.default.url(
        for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
      let sensitive = SensitiveText.containsCode([title, subtitle ?? "", body].joined(separator: " "))
      let capture = ProbeNotificationCapture(
        id: UUID(),
        recordedAt: Date(),
        receivedAt: receivedAt ?? Date(),
        channel: channel.rawValue,
        bank: bank.rawValue,
        bundleIdentifier: bundleIdentifier,
        appName: appName,
        title: sensitive ? "" : title,
        subtitle: sensitive ? nil : subtitle,
        body: sensitive ? "" : body,
        sender: sender,
        recipients: recipients,
        skipped: sensitive ? "sensitive" : nil)
      try await ProbeNotificationLog.shared.append(capture, in: base)
      return .result(dialog: "Đã ghi thông báo")
    }
  }

  nonisolated struct ProbeShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
      AppShortcut(
        intent: RecordNotificationIntent(),
        phrases: ["Record notification in \(.applicationName)"],
        shortTitle: "Record Notification",
        systemImageName: "bell.badge")
      AppShortcut(
        intent: RecordNotificationIntent(bank: .mb),
        phrases: ["Record MB notification in \(.applicationName)"],
        shortTitle: "Record MB Notification",
        systemImageName: "bell.badge")
      AppShortcut(
        intent: RecordNotificationIntent(bank: .techcombank),
        phrases: ["Record Techcombank notification in \(.applicationName)"],
        shortTitle: "Record Techcombank Notification",
        systemImageName: "bell.badge")
      AppShortcut(
        intent: RecordNotificationIntent(bank: .vietcombank),
        phrases: ["Record Vietcombank notification in \(.applicationName)"],
        shortTitle: "Record Vietcombank Notification",
        systemImageName: "bell.badge")
      AppShortcut(
        intent: RecordNotificationIntent(bank: .timo),
        phrases: ["Record Timo notification in \(.applicationName)"],
        shortTitle: "Record Timo Notification",
        systemImageName: "bell.badge")
      AppShortcut(
        intent: RecordNotificationIntent(bank: .momo),
        phrases: ["Record MoMo notification in \(.applicationName)"],
        shortTitle: "Record MoMo Notification",
        systemImageName: "bell.badge")
    }

  }
#endif
