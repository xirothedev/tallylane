import Foundation

public enum WorkSection: String, CaseIterable, Identifiable, Codable, Sendable {
  case automations, suggested, tasks
  public var id: Self { self }
  public var titleKey: String { "work.section.\(rawValue)" }
  public var symbol: String {
    switch self {
    case .automations: "bolt.circle"
    case .suggested: "sparkles"
    case .tasks: "checklist"
    }
  }
}

public enum PrototypeStatus: String, CaseIterable, Codable, Sendable {
  public static let taskOptions: [Self] = [.backlog, .todo, .inProgress, .completed]
  case draft, awaitingApproval, approvedDemo, paused, suggested, backlog, todo, inProgress,
    completed
  public var titleKey: String { "status.\(rawValue)" }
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

public struct PrototypeWorkItem: Identifiable, Codable, Equatable, Sendable {
  public let id: String
  public internal(set) var section: WorkSection
  public let titleKey: String
  public let summaryKey: String
  public internal(set) var status: PrototypeStatus
  public internal(set) var sourceIDs: [String] = []
  public internal(set) var originInboxID: String?
  public internal(set) var scheduleKey = "draft.schedule.body"
  public internal(set) var customTitle: String?
  public internal(set) var customSummary: String? = nil
  public internal(set) var customSchedule: String?
  public internal(set) var dueDate: Date?
  public internal(set) var automation: AutomationConfiguration?
  public internal(set) var savedTaskProperties: TaskProperties? = nil
  public internal(set) var savedDocumentIDs: [UUID]? = nil

  public var taskProperties: TaskProperties { savedTaskProperties ?? .init() }
  public var documentIDs: [UUID] { savedDocumentIDs ?? [] }
}

public struct AutomationConfiguration: Equatable, Codable, Sendable {
  public enum Timing: String, CaseIterable, Codable, Sendable {
    case existing, manual, once, weekly
    public var titleKey: String { "automation.timing.\(rawValue)" }
  }

  public enum Action: String, CaseIterable, Codable, Sendable {
    case showInAgent, notifyInbox
    public var titleKey: String { "automation.action.\(rawValue)" }
  }

  public var instructions: String
  public var timing: Timing
  public var date: Date
  public let timeZoneID: String
  public var actions: Set<Action>

  public init(
    instructions: String, timing: Timing = .manual, date: Date = Date(),
    timeZoneID: String = "Asia/Ho_Chi_Minh", actions: Set<Action> = [.showInAgent]
  ) {
    self.instructions = instructions
    self.timing = timing
    self.date = date
    self.timeZoneID = timeZoneID
    self.actions = actions
  }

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

/// The decision recorded for an Inbox item. Read state is separate from it.
public enum InboxOutcome: String, Equatable, Sendable {
  case pending, accepted, dismissed, superseded, invalidated
}

public struct PrototypeInboxItem: Identifiable {
  public enum Kind: String { case draft, finding, review, result, task }
  public let id: String
  public let kind: Kind
  public internal(set) var titleKey: String
  public internal(set) var bodyKey: String
  public internal(set) var sourceIDs: [String]
  public internal(set) var workID: String?
  public internal(set) var isRead = false
  public internal(set) var isHelpful: Bool?
  public internal(set) var outcome: InboxOutcome = .pending
  // Publication is distinct from source dates, task dates, and read time.
  public internal(set) var publishedAt: Date?
}

public enum PrototypeTaskBadge: Equatable {
  case backlog, notStarted, inProgress, completed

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

  public var symbol: String {
    switch self {
    case .backlog: "circle.dotted"
    case .notStarted: "circle"
    case .inProgress: "circle.lefthalf.filled"
    case .completed: "checkmark.circle.fill"
    }
  }

  public var titleKey: String {
    switch self {
    case .backlog: "status.backlog"
    case .notStarted: "inbox.task.notStarted"
    case .inProgress: "inbox.task.inProgress"
    case .completed: "inbox.task.completed"
    }
  }
}

public enum PublicationAge: Equatable {
  case justNow, today
  case days(Int)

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

public struct PrototypeSource: Identifiable {
  public let id: String
  public let titleKey: String
  public let noteKey: String
  public let amountVND: Int64
  public let date: Date
  public let importSourceKey: String
  public var accountKey: String?
  public var categoryKey: String?

  /// Labels explicitly supplied in a transaction memo. A label never confirms
  /// a category or identifies the Spending account or Import source.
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

public struct PrototypeMessage: Identifiable {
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
  public let id = UUID()
  public let content: Content
  public let attachment: ChatContext?
}

public enum PrototypeScenario: String, CaseIterable {
  case samples, empty, failure
  public var titleKey: String { "demo.scenario.\(rawValue)" }
}

public enum PrototypeAppearance: String, CaseIterable {
  case system, light, dark
  public var titleKey: String { "demo.appearance.\(rawValue)" }
}

public enum PrototypeRoute: Hashable {
  case document(UUID)
  case project(UUID)
  case recordedTransaction(UUID)
  case source(String)
  case work(String)
  case section(WorkSection)
  case inbox(String)
}

public enum PrototypeDetail: Hashable {
  case work(String)
  case inbox(String)
}

// Session-local identities keep Inbox and Work items distinct even when IDs match.
public enum ChatContext: Hashable, Identifiable {
  case general
  case work(String)
  case inbox(String)
  public var id: Self { self }
}
