import Foundation
import TallylanePrototype

/// Personal work kept as account records on the server. Nothing is written to the device; the only
/// client copy is the store's in-memory snapshot and the record revisions kept here.
actor ServerPersonalWork: PersonalWorkPersistence {
  private struct Reference {
    let id: UUID
    let kind: AccountDataType
    var revision: Int
  }

  /// The entities found in the account records, and where each one lives.
  private struct Loaded {
    var references: [String: Reference] = [:]
    private var tasks: [(Date, PrototypeWorkItem)] = []
    private var projects: [(Date, PersonalProject)] = []
    private var documents: [PersonalDocument] = []
    private var automations: [(Date, PrototypeWorkItem)] = []
    private var removedFixtures: Set<String> = []

    mutating func read(_ record: AccountDataRecord) throws {
      // Records written by other clients carry no type and are left alone.
      guard case .string(let type) = record.payload["type"], let data = record.payload["data"],
        let key = try add(type, data, createdAt: record.createdAt)
      else { return }
      references[key] = Reference(id: record.id, kind: record.kind, revision: record.revision)
    }

    /// Returns the entity's key, or nil for an unknown type or a second record of one entity.
    private mutating func add(_ type: String, _ data: JSONValue, createdAt: Date) throws -> String?
    {
      switch type {
      case "task":
        let task = try entity(PrototypeWorkItem.self, from: data)
        return claim(key(task: task.id)) { tasks.append((createdAt, task)) }
      case "automation":
        let automation = try entity(PrototypeWorkItem.self, from: data)
        guard automation.section == .automations else { return nil }
        return claim(key(automation: automation.id)) {
          automations.append((createdAt, automation))
        }
      case "project":
        let project = try entity(PersonalProject.self, from: data)
        return claim(key(project: project.id)) { projects.append((createdAt, project)) }
      case "document":
        let document = try entity(PersonalDocument.self, from: data)
        return claim(key(document: document.id)) { documents.append(document) }
      case removedFixturesKey:
        let ids = try entity(Set<String>.self, from: data)
        return claim(removedFixturesKey) { removedFixtures = ids }
      default:
        return nil
      }
    }

    private func claim(_ key: String, keep: () -> Void) -> String? {
      guard references[key] == nil else { return nil }
      keep()
      return key
    }

    var snapshot: PersonalWorkSnapshot {
      PersonalWorkSnapshot(
        tasks: tasks.sorted { $0.0 > $1.0 }.map(\.1),
        removedFixtureTaskIDs: removedFixtures,
        projects: projects.sorted { $0.0 < $1.0 }.map(\.1),
        documents: documents.sorted { $0.updatedAt > $1.updatedAt },
        automations: automations.sorted { $0.0 > $1.0 }.map(\.1))
    }
  }

  private let records: AccountDataAPIClient
  private var references: [String: Reference] = [:]

  private let legacy: LegacyPersonalWork?

  init(api: ServerAPIClient, legacy: LegacyPersonalWork? = nil) {
    records = AccountDataAPIClient(api: api)
    self.legacy = legacy
  }

  func load() async throws -> PersonalWorkSnapshot {
    let stored = try await read()
    do {
      return try await importLegacy(into: stored)
    } catch {
      // The device database stays for the next load; show what the server has.
      return try await read()
    }
  }

  /// Adds whatever the device database has that the account does not.
  private func importLegacy(into stored: PersonalWorkSnapshot) async throws
    -> PersonalWorkSnapshot
  {
    guard let legacy, let (old, files) = try legacy.read() else { return stored }
    var attachments: [DocumentAttachmentInput] = []
    var incomplete = false
    let known = Set(stored.documents.map(\.id))
    let documents = old.documents.filter { !known.contains($0.id) }.map { document in
      var moved = document
      moved.attachments = document.attachments.filter { attachment in
        guard let bytes = files[attachment.id],
          let input = try? DocumentAttachmentInput(
            id: attachment.id, name: attachment.name, bytes: bytes)
        else {
          incomplete = true
          return false
        }
        attachments.append(input)
        return true
      }
      return moved
    }
    let next = stored.adding(old, documents: documents)
    try await commit(next, replacing: stored, importing: attachments, removing: [])
    try legacy.finish(keeping: incomplete)
    return next
  }

  private func read() async throws -> PersonalWorkSnapshot {
    let stored: [AccountDataRecord]
    do {
      let work = try await records.list(kind: .work)
      let artifacts = try await records.list(kind: .artifact)
      stored = try await work + artifacts + records.list(kind: .automation)
    } catch {
      throw PersonalWorkError.unavailable
    }
    var loaded = Loaded()
    for record in stored { try loaded.read(record) }
    references = loaded.references
    return loaded.snapshot
  }

  func commit(
    _ snapshot: PersonalWorkSnapshot, replacing previous: PersonalWorkSnapshot,
    importing attachments: [DocumentAttachmentInput], removing attachmentIDs: Set<UUID>
  ) async throws {
    do {
      for attachment in attachments {
        try await upload(attachment)
      }
      let next = try Self.payloads(of: snapshot)
      let old = try Self.payloads(of: previous)
      for (key, entry) in next where old[key]?.payload != entry.payload {
        try await save(entry.payload, kind: entry.kind, key: key)
      }
      for key in old.keys where next[key] == nil {
        guard let reference = references[key] else { continue }
        try await records.delete(
          kind: reference.kind, id: reference.id, baseRevision: reference.revision)
        references[key] = nil
      }
    } catch ServerAPIError.conflict, ServerAPIError.notFound {
      throw PersonalWorkError.stale
    } catch ServerAPIError.quotaExceeded {
      throw PersonalWorkError.full
    } catch {
      throw PersonalWorkError.unavailable
    }
    // The records no longer point at these files, so a failed removal only leaves unused bytes.
    for id in attachmentIDs {
      _ = try? await records.api.perform(method: "DELETE", path: Self.path(attachment: id))
    }
  }

  func data(for attachmentID: UUID) async throws -> Data {
    do {
      let stored = try await records.api.decode(
        StoredAttachment.self, method: "GET", path: Self.path(attachment: attachmentID))
      guard let bytes = Data(base64Encoded: stored.contentsBase64) else {
        throw PersonalWorkError.unavailable
      }
      return bytes
    } catch {
      throw PersonalWorkError.unavailable
    }
  }

  private func upload(_ attachment: DocumentAttachmentInput) async throws {
    let body = try ServerJSON.encode(
      AttachmentUpload(contentsBase64: attachment.bytes.base64EncodedString()))
    _ = try await records.api.perform(
      method: "PUT", path: Self.path(attachment: attachment.metadata.id), body: body)
  }

  private func save(_ payload: AccountDataPayload, kind: AccountDataType, key: String) async throws
  {
    let record =
      if let reference = references[key] {
        try await records.update(
          kind: reference.kind, id: reference.id, baseRevision: reference.revision,
          payload: payload)
      } else {
        try await records.create(kind: kind, payload: payload)
      }
    references[key] = Reference(id: record.id, kind: record.kind, revision: record.revision)
  }

  private static func payloads(
    of snapshot: PersonalWorkSnapshot
  ) throws -> [String: (kind: AccountDataType, payload: AccountDataPayload)] {
    var result: [String: (kind: AccountDataType, payload: AccountDataPayload)] = [:]
    for task in snapshot.tasks {
      result[key(task: task.id)] = (.work, try payload("task", task))
    }
    for automation in snapshot.automations {
      result[key(automation: automation.id)] = (.automation, try payload("automation", automation))
    }
    for project in snapshot.projects {
      result[key(project: project.id)] = (.work, try payload("project", project))
    }
    for document in snapshot.documents {
      result[key(document: document.id)] = (.artifact, try payload("document", document))
    }
    if !snapshot.removedFixtureTaskIDs.isEmpty {
      result[removedFixturesKey] = (
        .work, try payload(removedFixturesKey, snapshot.removedFixtureTaskIDs.sorted())
      )
    }
    return result
  }

  private static func payload(_ type: String, _ value: some Encodable) throws -> AccountDataPayload
  {
    let data = try JSONEncoder().encode(value)
    return ["type": .string(type), "data": try JSONDecoder().decode(JSONValue.self, from: data)]
  }

  private static func path(attachment id: UUID) -> String {
    "v1/me/attachments/\(id.uuidString.lowercased())"
  }
}

nonisolated private let removedFixturesKey = "removedFixtures"

nonisolated private func entity<Value: Decodable>(_ type: Value.Type, from value: JSONValue) throws
  -> Value
{
  try JSONDecoder().decode(type, from: JSONEncoder().encode(value))
}

nonisolated private func key(task id: String) -> String { "task:\(id)" }
nonisolated private func key(automation id: String) -> String { "automation:\(id)" }
nonisolated private func key(project id: UUID) -> String { "project:\(id.uuidString)" }
nonisolated private func key(document id: UUID) -> String { "document:\(id.uuidString)" }

nonisolated private struct AttachmentUpload: Encodable {
  let contentsBase64: String
}

nonisolated private struct StoredAttachment: Decodable {
  let contentsBase64: String
}

/// Stands in when no server is configured, so the app never pretends that work was saved.
struct UnavailablePersonalWork: PersonalWorkPersistence {
  func load() async throws -> PersonalWorkSnapshot { throw PersonalWorkError.unavailable }
  func commit(
    _ snapshot: PersonalWorkSnapshot, replacing previous: PersonalWorkSnapshot,
    importing attachments: [DocumentAttachmentInput], removing attachmentIDs: Set<UUID>
  ) async throws {
    throw PersonalWorkError.unavailable
  }
  func data(for attachmentID: UUID) async throws -> Data { throw PersonalWorkError.unavailable }
}
