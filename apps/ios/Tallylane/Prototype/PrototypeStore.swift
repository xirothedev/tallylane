import Foundation
import Observation

/// Session-only conversations and Automation fixtures.
///
/// Personal work is stored by the persistence the app supplies.
@MainActor @Observable
public final class PrototypeStore {
  /// How a main-screen trigger should be presented.
  public enum MainTriggerKind {
    /// Show the trigger as both important and urgent.
    case importantAndUrgent
    /// Keep the trigger inside the agent conversation only.
    case agentOnly
    /// Show the trigger as an ordinary item.
    case ordinary
  }

  /// Urgent Notice.
  public struct UrgentNotice {
    /// Stable identifier.
    public let id: String
    /// Inbox ID.
    public let inboxID: String
  }

  /// Minimal metadata kept after an Automation is deleted; never its conversation.
  public struct AutomationReference: Equatable, Sendable {
    /// Stable identifier.
    public let id: String
    /// Title Key.
    public let titleKey: String
    /// Custom Title.
    public let customTitle: String?
    /// Deleted At.
    public let deletedAt: Date
  }

  struct AutomationChat {
    var session = UnifiedChatSession()
    var messages: [PrototypeMessage] = []
    var components: [ConversationComponent] = []
    var sections = ConversationSections()
    var questionFlow: AskQuestionFlow?
  }

  /// Work.
  public internal(set) var work: [PrototypeWorkItem] = []
  /// Inbox.
  public internal(set) var inbox: [PrototypeInboxItem] = []
  /// Actionable items first, then unread, then read; newest first in each group.
  public var orderedInbox: [PrototypeInboxItem] { InboxOrdering.ordered(inbox) }
  /// Chat Session .
  public internal(set) var chatSession = UnifiedChatSession()
  /// Messages.
  public internal(set) var messages: [PrototypeMessage] = []
  /// Standalone components in the main chat timeline.
  public internal(set) var mainChatComponents: [ConversationComponent] = []
  /// Completion summaries delivered from Agent threads to the main chat.
  public internal(set) var mainChatThreadCompletions: [AgentThreadCompletion] = []
  var agentThreads: [String: AgentThread] = [:]
  var threadOrder: [String] = []
  var automationThreadCompletions: [String: [AgentThreadCompletion]] = [:]
  var pendingThreadContextReplacement: [String: ThreadDefaultContext] = [:]
  /// Question Flow.
  public internal(set) var questionFlow: AskQuestionFlow?
  /// Unfinished Question Flow.
  public internal(set) var unfinishedQuestionFlow: AskQuestionFlow?
  /// Chat Composition Active .
  public internal(set) var chatCompositionActive = false
  var automationChats: [String: AutomationChat] = [:]
  var mainSections = ConversationSections()
  var mainQueue = ConversationQueue()
  var triggerInbox: [String: String] = [:]
  var urgentNotices: [UrgentNotice] = []
  /// Deleted Automations.
  public internal(set) var deletedAutomations: [String: AutomationReference] = [:]
  static let greetingKey = "dev.xirothedev.tallylane.prototype.lastGreeting"
  let preferences: UserDefaults?
  let preferencesDomain: String?
  var visits: ChatVisitPolicy
  @ObservationIgnored let personalPersistence: (any PersonalWorkPersistence)?
  var personalWork = PersonalWorkSnapshot()
  @ObservationIgnored var transientAttachments: [UUID: Data] = [:]
  @ObservationIgnored var personalWritePending = false
  /// The last queued write; later writes wait for it so they reach storage in order.
  @ObservationIgnored var personalCommit: Task<Void, Never>?
  /// Raised when a write fails, so writes queued behind it are dropped.
  @ObservationIgnored var personalGeneration = 0
  /// True while storage has not answered yet; writes are refused so nothing is overwritten.
  public private(set) var personalWorkLoading = false
  /// True when personal-work storage could not be opened or written.
  public internal(set) var personalWorkUnavailable = false

  #if DEBUG
    /// Draft Timeline Event.
    public struct DraftTimelineEvent: Sendable {
      /// Order.
      public let order: Int
      /// Name.
      public let name: String
      /// Context.
      public let context: String
      /// Value.
      public let value: String
      /// Value Length.
      public let valueLength: Int
    }
    /// Draft Timeline.
    public private(set) var draftTimeline: [DraftTimelineEvent] = []
    /// Draft Timeline Recording .
    public var draftTimelineRecording = false
    /// Record Draft Event.
    public func recordDraftEvent(_ name: String, context: String, value: String) {
      guard draftTimelineRecording else { return }
      draftTimeline.append(
        .init(
          order: draftTimeline.count, name: name, context: context, value: value,
          valueLength: value.count))
    }
  #endif

  /// Messages.
  public func messages(for context: ChatContext) -> [PrototypeMessage] {
    messages
  }
  /// Draft.
  public func draft(for context: ChatContext) -> String {
    chatSession.draft
  }
  /// Set Draft.
  public func setDraft(_ value: String, for context: ChatContext) {
    chatSession.draft = value
    #if DEBUG
      recordDraftEvent("store.setDraft", context: String(describing: context), value: value)
    #endif
  }
  /// Scenario.
  public internal(set) var scenario: PrototypeScenario = .samples
  /// Appearance.
  public var appearance: PrototypeAppearance = .system
  /// Feedback Key.
  public internal(set) var feedbackKey: String?
  /// Shows Debug Menu.
  public let showsDebugMenu: Bool
  #if DEBUG
    /// Shows Draft Timeline Debug.
    public let showsDraftTimelineDebug: Bool
  #endif

  /// Creates a value.
  public init(
    arguments: [String] = [], preferences: UserDefaults? = nil, preferencesDomain: String? = nil,
    personalPersistence: (any PersonalWorkPersistence)? = nil
  ) {
    self.personalPersistence = personalPersistence
    personalWorkLoading = personalPersistence != nil
    self.preferences = preferences
    self.preferencesDomain = preferencesDomain
    let stored: Date?
    if let preferences, let preferencesDomain {
      stored = preferences.persistentDomain(forName: preferencesDomain)?[Self.greetingKey] as? Date
    } else {
      stored = nil
    }
    visits = ChatVisitPolicy(lastGreeting: stored)
    showsDebugMenu =
      arguments.contains("-prototype-debug-menu")
      || arguments.contains("-prototype-scenario")
      || arguments.contains("-prototype-appearance")
    #if DEBUG
      showsDraftTimelineDebug = arguments.contains("-debug-draft-timeline")
      draftTimelineRecording = showsDraftTimelineDebug
    #endif
    load(.samples)
    applyLaunchArguments(arguments)
    #if DEBUG
      applyDebugLaunchDemos(arguments)
    #endif
  }

  /// Reads personal work from storage, after any queued write has finished.
  public func loadPersonalWork() async {
    guard personalPersistence != nil else { return }
    await personalCommit?.value
    guard !personalWritePending else { return }
    let generation = personalGeneration
    let revision = personalWork.revision
    do {
      let latest = try await personalPersistence?.load() ?? PersonalWorkSnapshot()
      // A write made while loading is newer than what was read.
      guard generation == personalGeneration, revision == personalWork.revision else { return }
      adoptPersonalWork(latest)
      personalWorkUnavailable = false
    } catch {
      personalWorkUnavailable = true
    }
    personalWorkLoading = false
  }

  /// Waits for queued writes; used before the app is suspended and in tests.
  public func flushPersonalWork() async {
    await personalCommit?.value
  }

  private func applyLaunchArguments(_ arguments: [String]) {
    if let index = arguments.firstIndex(of: "-prototype-scenario"),
      arguments.indices.contains(index + 1),
      let scenario = PrototypeScenario(rawValue: arguments[index + 1])
    {
      load(scenario)
    }
    if let index = arguments.firstIndex(of: "-prototype-appearance"),
      arguments.indices.contains(index + 1),
      let appearance = PrototypeAppearance(rawValue: arguments[index + 1])
    {
      self.appearance = appearance
    }
  }

  #if DEBUG
    private func applyDebugLaunchDemos(_ arguments: [String]) {
      if arguments.contains("-prototype-section-demo") {
        let start = Date(timeIntervalSince1970: 1_000)
        _ = send("Yêu cầu mẫu thứ nhất", at: start)
        _ = send("Yêu cầu mẫu tiếp theo", at: start.addingTimeInterval(1_800))
      }
      if arguments.contains("-prototype-urgent-demo") {
        _ = enqueueMainTrigger(
          id: "sample-rent-alert", group: "rent", kind: .importantAndUrgent,
          inboxID: "rent-proposal", requiresReview: true)
      }
      if arguments.contains("-prototype-unfinished-demo"),
        let question = ChatQuestion(
          id: "sample-frequency", prompt: "Bạn muốn xem thông tin khi nào?", mode: .single,
          options: [
            .init(id: "weekly", label: "Hằng tuần", note: "Mỗi tuần"),
            .init(id: "monthly", label: "Hằng tháng", note: "Mỗi tháng"),
          ])
      {
        let earlier = Date().addingTimeInterval(-1_801)
        _ = startQuestions([question], at: earlier)
        _ = selectQuestionOption("weekly", at: earlier)
        _ = closeQuestions(at: earlier)
      }
    }
  #endif

  /// Load.
  public func load(_ scenario: PrototypeScenario) {
    self.scenario = scenario
    work = scenario == .samples ? PrototypeFixtures.work : []
    work.removeAll { fixture in
      personalWork.removedFixtureTaskIDs.contains(fixture.id)
        || personalWork.tasks.contains { $0.id == fixture.id }
        || personalWork.automations.contains { $0.id == fixture.id }
    }
    work.insert(contentsOf: personalWork.tasks + personalWork.automations, at: 0)
    inbox = scenario == .samples ? PrototypeFixtures.inbox(now: Date()) : []
    for index in inbox.indices {
      if let task = personalWork.tasks.first(where: { $0.originInboxID == inbox[index].id }) {
        inbox[index].workID = task.id
      } else if let workID = inbox[index].workID,
        personalWork.removedFixtureTaskIDs.contains(workID)
      {
        inbox[index].workID = nil
      }
    }
    chatSession = UnifiedChatSession()
    chatCompositionActive = false
    messages = []
    mainChatComponents = []
    mainChatThreadCompletions = []
    agentThreads = [:]
    threadOrder = []
    automationThreadCompletions = [:]
    pendingThreadContextReplacement = [:]
    automationChats = [:]
    mainSections = ConversationSections()
    mainQueue = ConversationQueue()
    triggerInbox = [:]
    urgentNotices = []
    questionFlow = nil
    unfinishedQuestionFlow = nil
    visits.clearUnfinished()
    deletedAutomations = [:]
    feedbackKey = nil
    resolveInboxForApprovedAutomations()
  }

}
