import Foundation

public struct TaskFields: Equatable, Sendable {
  public var title: String
  public var note: String
  public var dueDate: Date?
  public var status: PrototypeStatus
  public var properties: TaskProperties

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

public struct TaskProperties: Codable, Equatable, Sendable {
  public enum Priority: String, Codable, CaseIterable, Sendable {
    case none, urgent, high, medium, low
    public var titleKey: String { "task.priority.\(rawValue)" }
  }

  public enum Assignee: String, Codable, CaseIterable, Sendable {
    case unassigned, myself
    public var titleKey: String { "task.assignee.\(rawValue)" }
  }

  public var priority: Priority = .none
  public var assignee: Assignee = .unassigned
  public var labels: [String] = []
  public var projectID: UUID?

  public init() {}
}

public struct PersonalProject: Identifiable, Codable, Equatable, Sendable {
  public enum Icon: String, Codable, CaseIterable, Sendable {
    case folder, box, chart, calendar, flag, sparkles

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

  public enum Tint: String, Codable, CaseIterable, Sendable {
    case blue, teal, violet, amber, rose, slate
  }

  public let id: UUID
  public var title: String
  public var summary: String
  public var icon: Icon
  public var tint: Tint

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

  public init(from decoder: Decoder) throws {
    let fields = try decoder.container(keyedBy: CodingKeys.self)
    id = try fields.decode(UUID.self, forKey: .id)
    title = try fields.decode(String.self, forKey: .title)
    summary = try fields.decode(String.self, forKey: .summary)
    icon = try fields.decodeIfPresent(Icon.self, forKey: .icon) ?? .folder
    tint = try fields.decodeIfPresent(Tint.self, forKey: .tint) ?? .blue
  }
}

public struct PersonalDocument: Identifiable, Codable, Equatable, Sendable {
  public struct Attachment: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let name: String
    public let byteCount: Int

    public init(id: UUID = UUID(), name: String, byteCount: Int) {
      self.id = id
      self.name = name
      self.byteCount = byteCount
    }
  }

  public let id: UUID
  public var title: String
  public var body: String
  public var projectID: UUID?
  public var updatedAt: Date
  public var attachments: [Attachment]
  public var linkedDocumentIDs: [UUID]

  public init(id: UUID = UUID(), projectID: UUID? = nil) {
    self.id = id
    self.projectID = projectID
    title = ""
    body = ""
    updatedAt = .now
    attachments = []
    linkedDocumentIDs = []
  }
}

public struct DocumentAttachmentInput: Sendable {
  public static let byteLimit = 20 * 1_024 * 1_024
  public static let documentByteLimit = 60 * 1_024 * 1_024
  public let metadata: PersonalDocument.Attachment
  public let bytes: Data

  public init(name: String, bytes: Data) throws {
    guard !bytes.isEmpty, bytes.count <= Self.byteLimit else { throw PersonalWorkError.invalid }
    let sanitized = (name as NSString).lastPathComponent
    guard !sanitized.isEmpty, sanitized != ".", sanitized != "..",
      sanitized.utf8.count <= 240,
      sanitized.rangeOfCharacter(from: .controlCharacters) == nil
    else { throw PersonalWorkError.invalid }
    metadata = .init(name: sanitized, byteCount: bytes.count)
    self.bytes = bytes
  }
}

public enum PersonalWorkError: Error {
  case invalid, unavailable, stale
}

public struct PersonalWorkSnapshot: Codable, Sendable {
  public internal(set) var revision: UUID?
  public internal(set) var tasks: [PrototypeWorkItem] = []
  public internal(set) var removedFixtureTaskIDs: Set<String> = []
  public internal(set) var projects: [PersonalProject] = []
  public internal(set) var documents: [PersonalDocument] = []

  public init() {}
}

public protocol PersonalWorkPersistence: Sendable {
  func load() throws -> PersonalWorkSnapshot
  func commit(
    _ snapshot: PersonalWorkSnapshot, replacing previous: PersonalWorkSnapshot,
    importing attachments: [DocumentAttachmentInput], removing attachmentIDs: Set<UUID>
  ) throws
  func data(for attachmentID: UUID) throws -> Data
}
