import Foundation

/// Task Fields.
public struct TaskFields: Equatable, Sendable {
  /// Title.
  public var title: String
  /// Note.
  public var note: String
  /// Due Date.
  public var dueDate: Date?
  /// Status.
  public var status: PrototypeStatus
  /// Properties.
  public var properties: TaskProperties

  /// Creates a value.
  public init(
    title: String, note: String, dueDate: Date? = nil, status: PrototypeStatus = .todo,
    properties: TaskProperties = .init()
  ) {
    self.title = title
    self.note = note
    self.dueDate = dueDate
    self.status = status
    self.properties = properties
  }
}

/// Task Properties.
public struct TaskProperties: Codable, Equatable, Sendable {
  /// Priority.
  public enum Priority: String, Codable, CaseIterable, Sendable {
    case none, urgent, high, medium, low
    /// Title Key.
    public var titleKey: String { "task.priority.\(rawValue)" }
  }

  /// Assignee.
  public enum Assignee: String, Codable, CaseIterable, Sendable {
    case unassigned, myself
    /// Title Key.
    public var titleKey: String { "task.assignee.\(rawValue)" }
  }

  /// Priority.
  public var priority: Priority = .none
  /// Assignee.
  public var assignee: Assignee = .unassigned
  /// Labels.
  public var labels: [String] = []
  /// Project ID.
  public var projectID: UUID?

  /// Creates a value.
  public init() {}
}

/// Personal Project.
public struct PersonalProject: Identifiable, Codable, Equatable, Sendable {
  /// Icon.
  public enum Icon: String, Codable, CaseIterable, Sendable {
    case folder, box, chart, calendar, flag, sparkles

    /// Symbol.
    public var symbol: String {
      switch self {
      case .folder: "folder"
      case .box: "shippingbox"
      case .chart: "chart.bar"
      case .calendar: "calendar"
      case .flag: "flag"
      case .sparkles: "sparkles"
      }
    }
  }

  /// Tint.
  public enum Tint: String, Codable, CaseIterable, Sendable {
    case blue, teal, violet, amber, rose, slate
  }

  /// Stable identifier.
  public let id: UUID
  /// Title.
  public var title: String
  /// Summary.
  public var summary: String
  /// Icon.
  public var icon: Icon
  /// Tint.
  public var tint: Tint

  /// Creates a value.
  public init(
    id: UUID = UUID(), title: String = "", summary: String = "",
    icon: Icon = .folder, tint: Tint = .blue
  ) {
    self.id = id
    self.title = title
    self.summary = summary
    self.icon = icon
    self.tint = tint
  }

  private enum CodingKeys: String, CodingKey {
    case id, title, summary, icon, tint
  }

  /// Creates a value.
  public init(from decoder: Decoder) throws {
    let fields = try decoder.container(keyedBy: CodingKeys.self)
    id = try fields.decode(UUID.self, forKey: .id)
    title = try fields.decode(String.self, forKey: .title)
    summary = try fields.decode(String.self, forKey: .summary)
    icon = try fields.decodeIfPresent(Icon.self, forKey: .icon) ?? .folder
    tint = try fields.decodeIfPresent(Tint.self, forKey: .tint) ?? .blue
  }
}

/// Personal Artifact.
///
/// Document remains one Artifact kind.
public struct PersonalDocument: Identifiable, Codable, Equatable, Sendable {
  /// Attachment.
  public struct Attachment: Identifiable, Codable, Equatable, Sendable {
    /// Stable identifier.
    public let id: UUID
    /// Name.
    public let name: String
    /// Byte Count.
    public let byteCount: Int

    /// Creates a value.
    public init(id: UUID = UUID(), name: String, byteCount: Int) {
      self.id = id
      self.name = name
      self.byteCount = byteCount
    }
  }

  /// Stable identifier.
  public let id: UUID
  /// Title.
  public var title: String
  /// View content.
  public var body: String
  /// Project ID.
  public var projectID: UUID?
  /// Updated At.
  public var updatedAt: Date
  /// Attachments.
  public var attachments: [Attachment]
  /// Linked Document IDs.
  public var linkedDocumentIDs: [UUID]
  /// Artifact kind.
  ///
  /// Legacy Documents decode as Document.
  public var kind: ArtifactKind
  /// Optional summary shown on the Artifact page.
  public var summary: String
  /// Tabs.
  ///
  /// A legacy Document becomes one tab.
  public var tabs: [ArtifactTab]
  /// Local owner label.
  ///
  /// Empty means the current profile.
  public var ownerName: String
  /// Created At.
  public var createdAt: Date

  /// Creates a value.
  public init(id: UUID = UUID(), projectID: UUID? = nil, kind: ArtifactKind = .document) {
    self.id = id
    self.projectID = projectID
    self.kind = kind
    title = ""
    body = artifactStarterBody(for: kind)
    summary = ""
    updatedAt = .now
    createdAt = updatedAt
    attachments = []
    linkedDocumentIDs = []
    tabs = [ArtifactTab(body: body)]
    ownerName = ""
  }

  private enum CodingKeys: String, CodingKey {
    case id, title, body, projectID, updatedAt, attachments, linkedDocumentIDs
    case kind, summary, tabs, ownerName, createdAt
  }

  /// Creates a value.
  public init(from decoder: Decoder) throws {
    let fields = try decoder.container(keyedBy: CodingKeys.self)
    id = try fields.decode(UUID.self, forKey: .id)
    title = try fields.decode(String.self, forKey: .title)
    body = try fields.decode(String.self, forKey: .body)
    projectID = try fields.decodeIfPresent(UUID.self, forKey: .projectID)
    updatedAt = try fields.decode(Date.self, forKey: .updatedAt)
    attachments = try fields.decodeIfPresent([Attachment].self, forKey: .attachments) ?? []
    linkedDocumentIDs =
      try fields.decodeIfPresent([UUID].self, forKey: .linkedDocumentIDs) ?? []
    kind = try fields.decodeIfPresent(ArtifactKind.self, forKey: .kind) ?? .document
    summary = try fields.decodeIfPresent(String.self, forKey: .summary) ?? ""
    tabs = try fields.decodeIfPresent([ArtifactTab].self, forKey: .tabs) ?? []
    ownerName = try fields.decodeIfPresent(String.self, forKey: .ownerName) ?? ""
    createdAt = try fields.decodeIfPresent(Date.self, forKey: .createdAt) ?? updatedAt
    normalizeArtifactContent()
  }
}

/// Artifact is the personal-work name for a stored Document record.
public typealias Artifact = PersonalDocument

/// Document Attachment Input.
public struct DocumentAttachmentInput: Sendable {
  /// Byte Limit .
  public static let byteLimit = 3 * 1_024 * 1_024
  /// Document Byte Limit .
  public static let documentByteLimit = 60 * 1_024 * 1_024
  /// Metadata.
  public let metadata: PersonalDocument.Attachment
  /// Bytes.
  public let bytes: Data

  /// Creates a value.
  public init(id: UUID = UUID(), name: String, bytes: Data) throws {
    guard !bytes.isEmpty, bytes.count <= Self.byteLimit else { throw PersonalWorkError.invalid }
    let sanitized = (name as NSString).lastPathComponent
    guard !sanitized.isEmpty, sanitized != ".", sanitized != "..",
      sanitized.utf8.count <= 240,
      sanitized.rangeOfCharacter(from: .controlCharacters) == nil
    else { throw PersonalWorkError.invalid }
    metadata = .init(id: id, name: sanitized, byteCount: bytes.count)
    self.bytes = bytes
  }
}

/// Personal Work Error.
public enum PersonalWorkError: Error {
  case invalid, unavailable, stale, full
}

/// Personal Work Snapshot.
public struct PersonalWorkSnapshot: Codable, Sendable {
  /// Revision.
  public internal(set) var revision: UUID?
  /// Tasks.
  public internal(set) var tasks: [PrototypeWorkItem] = []
  /// Removed Fixture Task IDs.
  public internal(set) var removedFixtureTaskIDs: Set<String> = []
  /// Projects.
  public internal(set) var projects: [PersonalProject] = []
  /// Documents stored as Artifact records.
  ///
  /// The snapshot key stays `documents`.
  public internal(set) var documents: [PersonalDocument] = []

  /// Absent in snapshots that earlier builds wrote.
  var savedAutomations: [PrototypeWorkItem]?
  /// Automations the user created or changed.
  public var automations: [PrototypeWorkItem] { savedAutomations ?? [] }

  /// Creates a value.
  public init() {}

  /// Entities of an older snapshot that this one lacks, appended to it.
  public func adding(_ older: PersonalWorkSnapshot, documents extra: [PersonalDocument]) -> Self {
    var next = self
    next.tasks += older.tasks.filter { task in !tasks.contains { $0.id == task.id } }
    next.projects += older.projects.filter { item in !projects.contains { $0.id == item.id } }
    next.documents += extra
    let added = older.automations.filter { item in !automations.contains { $0.id == item.id } }
    if !added.isEmpty { next.savedAutomations = automations + added }
    next.removedFixtureTaskIDs.formUnion(older.removedFixtureTaskIDs)
    return next
  }

  /// Creates a value from stored entities.
  public init(
    tasks: [PrototypeWorkItem], removedFixtureTaskIDs: Set<String>, projects: [PersonalProject],
    documents: [PersonalDocument], automations: [PrototypeWorkItem] = []
  ) {
    savedAutomations = automations.isEmpty ? nil : automations
    self.tasks = tasks
    self.removedFixtureTaskIDs = removedFixtureTaskIDs
    self.projects = projects
    self.documents = documents
  }
}

/// Personal Work Persistence.
public protocol PersonalWorkPersistence: Sendable {
  /// Load.
  func load() async throws -> PersonalWorkSnapshot
  /// Store the difference between two snapshots.
  func commit(
    _ snapshot: PersonalWorkSnapshot, replacing previous: PersonalWorkSnapshot,
    importing attachments: [DocumentAttachmentInput], removing attachmentIDs: Set<UUID>
  ) async throws
  /// Attachment bytes.
  func data(for attachmentID: UUID) async throws -> Data
}
