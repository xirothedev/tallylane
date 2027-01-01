import Foundation

/// Work Section.
public enum WorkSection: String, CaseIterable, Identifiable, Codable, Sendable {
  case automations, suggested, tasks
  /// Stable identifier.
  public var id: Self { self }
  /// Title Key.
  public var titleKey: String { "work.section.\(rawValue)" }
  /// Symbol.
  public var symbol: String {
    switch self {
    case .automations: "bolt.circle"
    case .suggested: "sparkles"
    case .tasks: "checklist"
    }
  }
}

/// Prototype Status.
public enum PrototypeStatus: String, CaseIterable, Codable, Sendable {
  /// Task Options.
  public static let taskOptions: [Self] = [.backlog, .todo, .inProgress, .completed]
  case draft, awaitingApproval, approvedDemo, paused, suggested, backlog, todo, inProgress,
    completed
  /// Title Key.
  public var titleKey: String { "status.\(rawValue)" }
  /// Symbol.
  public var symbol: String {
    switch self {
    case .draft: "pencil.circle"
    case .awaitingApproval: "circle.dashed"
    case .approvedDemo: "checkmark.seal"
    case .paused: "pause.circle"
    case .suggested: "sparkle"
    case .backlog: "circle.dotted"
    case .todo: "circle"
    case .inProgress: "circle.lefthalf.filled"
    case .completed: "checkmark.circle.fill"
    }
  }
}

/// Prototype Work Item.
public struct PrototypeWorkItem: Identifiable, Codable, Equatable, Sendable {
  /// Stable identifier.
  public let id: String
  /// Section.
  public internal(set) var section: WorkSection
  /// Title Key.
  public let titleKey: String
  /// Summary Key.
  public let summaryKey: String
  /// Status.
  public internal(set) var status: PrototypeStatus
  /// Source IDs.
  public internal(set) var sourceIDs: [String] = []
  /// Origin Inbox ID.
  public internal(set) var originInboxID: String?
  /// Schedule Key .
  public internal(set) var scheduleKey = "draft.schedule.body"
  /// Custom Title.
  public internal(set) var customTitle: String?
  /// Custom Summary.
  public internal(set) var customSummary: String?
  /// Custom Schedule.
  public internal(set) var customSchedule: String?
  /// Due Date.
  public internal(set) var dueDate: Date?
  /// Automation.
  public internal(set) var automation: AutomationConfiguration?
  /// Saved Task Properties.
  public internal(set) var savedTaskProperties: TaskProperties?
  /// Saved Document IDs.
  public internal(set) var savedDocumentIDs: [UUID]?

  /// Task Properties.
  public var taskProperties: TaskProperties { savedTaskProperties ?? .init() }
  /// Document IDs.
  public var documentIDs: [UUID] { savedDocumentIDs ?? [] }
}

/// The real transactions an approved Automation may read.
///
/// A scope covers transactions recorded after the approval too.
public enum AutomationDataScope: Codable, Equatable, Hashable, Sendable {
  case allTransactions
  case bankAccount(bankCode: String?, accountNumber: String)

  /// The server's rule, so one account written two ways stays one choice.
  public static func normalizedAccount(_ number: String) -> String? {
    let digits = number.filter { $0.isASCII && $0.isNumber }
    if digits.count >= 4 { return digits }
    let token = number.folding(options: .diacriticInsensitive, locale: nil).uppercased()
      .split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
      .joined(separator: "_")
    return token.isEmpty ? nil : token
  }

  /// A bank account scope needs an account number that can match a transaction.
  public var isValid: Bool {
    guard case .bankAccount(_, let number) = self else { return true }
    return Self.normalizedAccount(number) != nil
  }

  /// The masked account number, or nil for all transactions.
  ///
  /// Shows the last four characters, or as many more as it takes to differ from every other
  /// account at the same bank.
  public func maskedAccount(among others: [AutomationDataScope]) -> String? {
    guard case .bankAccount(let bankCode, let number) = self else { return nil }
    let rivals = others.compactMap { other -> String? in
      guard case .bankAccount(let otherBank, let otherNumber) = other,
        otherBank == bankCode, otherNumber != number
      else { return nil }
      return otherNumber
    }
    var length = 4
    while length < number.count,
      rivals.contains(where: { $0.suffix(length) == number.suffix(length) })
    {
      length += 1
    }
    return length < number.count ? "••\(number.suffix(length))" : number
  }
}

/// Automation Configuration.
public struct AutomationConfiguration: Equatable, Codable, Sendable {
  /// Timing.
  public enum Timing: String, CaseIterable, Codable, Sendable {
    case existing, manual, once, weekly
    /// Title Key.
    public var titleKey: String { "automation.timing.\(rawValue)" }
  }

  /// Action.
  public enum Action: String, CaseIterable, Codable, Sendable {
    case showInAgent, notifyInbox
    /// Title Key.
    public var titleKey: String { "automation.action.\(rawValue)" }
  }

  /// Instructions.
  public var instructions: String
  /// Timing.
  public var timing: Timing
  /// Date.
  public var date: Date
  /// Time Zone ID.
  public let timeZoneID: String
  /// Actions.
  public var actions: Set<Action>
  /// Nil until the user picks one; sample data uses source references instead.
  public var dataScope: AutomationDataScope?

  /// Creates a value.
  public init(
    instructions: String, timing: Timing = .manual, date: Date = Date(),
    timeZoneID: String = "Asia/Ho_Chi_Minh", actions: Set<Action> = [.showInAgent],
    dataScope: AutomationDataScope? = nil
  ) {
    self.instructions = instructions
    self.timing = timing
    self.date = date
    self.timeZoneID = timeZoneID
    self.actions = actions
    self.dataScope = dataScope
  }

  /// Schedule.
  public func schedule() throws -> AutomationSchedule? {
    if timing == .manual || timing == .existing { return nil }
    guard let zone = TimeZone(identifier: timeZoneID), date.timeIntervalSince1970.isFinite
    else { throw AutomationScheduleError.invalidTimeZone }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    let month = calendar.component(.month, from: date)
    let day = calendar.component(.day, from: date)
    let time = try TimeOfDay(
      hour: calendar.component(.hour, from: date), minute: calendar.component(.minute, from: date))
    if timing == .weekly {
      return try AutomationSchedule(
        weeklyOn: calendar.component(.weekday, from: date), at: time, timeZone: timeZoneID)
    }
    let dayOfYear = ScheduleDate(
      year: calendar.component(.year, from: date), month: month, day: day)
    return try AutomationSchedule(onceOn: dayOfYear, at: time, timeZone: timeZoneID)
  }
}

/// The decision recorded for an Inbox item.
///
/// Read state is separate from it.
public enum InboxOutcome: String, Equatable, Sendable {
  case pending, accepted, dismissed, superseded, invalidated
}

/// Prototype Inbox Item.
public struct PrototypeInboxItem: Identifiable {
  /// Kind.
  public enum Kind: String { case draft, finding, review, result, task }
  /// Stable identifier.
  public let id: String
  /// Kind.
  public let kind: Kind
  /// Title Key.
  public internal(set) var titleKey: String
  /// Body Key.
  public internal(set) var bodyKey: String
  /// Source IDs.
  public internal(set) var sourceIDs: [String]
  /// Work ID.
  public internal(set) var workID: String?
  /// Is Read .
  public internal(set) var isRead = false
  /// Is Helpful.
  public internal(set) var isHelpful: Bool?
  /// Outcome.
  public internal(set) var outcome: InboxOutcome = .pending
  /// Publication time, distinct from source dates, task dates, and read time.
  public internal(set) var publishedAt: Date?
}

/// Prototype Task Badge.
public enum PrototypeTaskBadge: Equatable {
  case backlog, notStarted, inProgress, completed

  /// Creates a value.
  public init?(section: WorkSection, status: PrototypeStatus) {
    guard section == .tasks else { return nil }
    switch status {
    case .backlog: self = .backlog
    case .todo: self = .notStarted
    case .inProgress: self = .inProgress
    case .completed: self = .completed
    default: return nil
    }
  }

  /// Symbol.
  public var symbol: String {
    switch self {
    case .backlog: "circle.dotted"
    case .notStarted: "circle"
    case .inProgress: "circle.lefthalf.filled"
    case .completed: "checkmark.circle.fill"
    }
  }

  /// Title Key.
  public var titleKey: String {
    switch self {
    case .backlog: "status.backlog"
    case .notStarted: "status.todo"
    case .inProgress: "status.inProgress"
    case .completed: "status.completed"
    }
  }
}

/// Publication Age.
public enum PublicationAge: Equatable {
  case justNow, today
  case days(Int)

  /// Calculate.
  public static func calculate(publishedAt: Date?, now: Date, calendar: Calendar) -> Self? {
    guard let publishedAt, publishedAt <= now else { return nil }
    let days = calendar.dateComponents(
      [.day], from: calendar.startOfDay(for: publishedAt), to: calendar.startOfDay(for: now)
    ).day
    guard let days, days >= 0 else { return nil }
    if days > 0 { return .days(days) }
    return now.timeIntervalSince(publishedAt) < 60 ? .justNow : .today
  }
}

/// Prototype Source.
public struct PrototypeSource: Identifiable {
  /// Stable identifier.
  public let id: String
  /// Title Key.
  public let titleKey: String
  /// Note Key.
  public let noteKey: String
  /// Amount VND.
  public let amountVND: Int64
  /// Date.
  public let date: Date
  /// Import Source Key.
  public let importSourceKey: String
  /// Account Key.
  public var accountKey: String?
  /// Category Key.
  public var categoryKey: String?

  /// Labels explicitly supplied in a transaction memo.
  ///
  /// A label never confirms a category or identifies the Spending account or Import source.
  public func labels(in memo: String) -> [String] {
    var result: [String] = []
    var seen: Set<String> = []
    for word in memo.split(whereSeparator: \.isWhitespace) where word.first == "#" {
      let label = word.dropFirst().prefix { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
      guard label.first?.isLetter == true, label.count <= 32,
        seen.insert(label.lowercased()).inserted
      else { continue }
      result.append("#" + label)
      if result.count == 3 { break }
    }
    return result
  }
}

/// Prototype Message.
public struct PrototypeMessage: Identifiable {
  /// Content.
  public enum Content {
    case user(String)
    case sampleReply
    case automationReply
    case automationIntakeQuestion(String)
    case automationDraft(String)
    case greeting(ChatVisitPolicy.Greeting)
    case sectionRecap(ConversationSections.Recap)
    case questionAnswers([AskQuestionFlow.Answer])
    #if DEBUG && (os(Linux) || os(macOS) || targetEnvironment(simulator))
      case codeSampleTotal(SyntheticCodeBroker.TotalComponent)
    #endif
  }
  /// Id .
  public let id = UUID()
  /// Content.
  public let content: Content
  /// Attachment.
  public let attachment: ChatContext?
}

/// Prototype Scenario.
public enum PrototypeScenario: String, CaseIterable {
  case samples, empty, failure
  /// Title Key.
  public var titleKey: String { "demo.scenario.\(rawValue)" }
}

/// Prototype Appearance.
public enum PrototypeAppearance: String, CaseIterable {
  case system, light, dark
  /// Title Key.
  public var titleKey: String { "demo.appearance.\(rawValue)" }
}

/// Prototype Route.
public enum PrototypeRoute: Hashable {
  /// The document library.
  case documents
  /// Synced transactions that wait for the owner's decision.
  case transactionReview
  case document(UUID)
  case project(UUID)
  case recordedTransaction(UUID)
  case source(String)
  case work(String)
  case section(WorkSection)
  case inbox(String)
}

/// Prototype Detail.
public enum PrototypeDetail: Hashable {
  case work(String)
  case inbox(String)
}

/// Session-local identity that keeps Inbox and Work items distinct even when IDs match.
public enum ChatContext: Hashable, Identifiable {
  case general
  case work(String)
  case inbox(String)
  /// Stable identifier.
  public var id: Self { self }
}
