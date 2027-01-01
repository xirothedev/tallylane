import Foundation
import GRDB
import TallylanePrototype
import Testing

@testable import Tallylane

@MainActor struct PersonalWorkDatabaseTests {
  @Test func reopensTaskProjectDocumentAndBytesAndPreservesUnavailableLinks() async throws {
    let folder = temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: folder) }
    let first = try open(folder)
    let project = PersonalProject(title: "Đối soát")
    #expect(first.saveProject(project))
    var properties = TaskProperties()
    properties.assignee = .myself
    properties.priority = .high
    properties.labels = ["Thuế", "thuế", "Hóa đơn"]
    properties.projectID = project.id
    let due = Date(timeIntervalSinceReferenceDate: 850_000_000)
    let taskID = try #require(
      first.createTask(
        .init(
          title: "Kiểm tra sao kê", note: "Soát hóa đơn", dueDate: due,
          status: .backlog, properties: properties)))
    let file = try DocumentAttachmentInput(name: "synthetic.txt", bytes: Data("sample".utf8))
    var document = PersonalDocument(projectID: project.id)
    document.title = "Ghi chú tháng mười hai"
    document.body = "## Những khoản cần xem"
    document.attachments.append(file.metadata)

    #expect(await first.saveDocument(document, importing: [file], linkingTaskID: taskID))
    let second = try open(folder)
    let task = try #require(second.item(taskID))
    #expect(task.status == .backlog)
    #expect(task.dueDate == due)
    #expect(task.taskProperties.assignee == .myself)
    #expect(task.taskProperties.priority == .high)
    #expect(task.taskProperties.labels == ["Thuế", "Hóa đơn"])
    #expect(task.documentIDs == [document.id])
    #expect(second.document(document.id)?.body == document.body)
    #expect(try await second.attachmentData(file.metadata.id, in: document.id) == file.bytes)
    #expect(second.deleteProject(project.id))
    #expect(second.document(document.id)?.projectID == nil)
    #expect(second.item(taskID)?.taskProperties.projectID == nil)
    #expect(await second.deleteDocument(document.id))

    let reopened = try open(folder)
    #expect(reopened.item(taskID)?.documentIDs == [document.id])
    #expect(reopened.document(document.id) == nil)
    #expect(throws: PersonalWorkError.self) {
      try PersonalWorkDatabase(in: folder).data(for: file.metadata.id)
    }
    #expect(reopened.setDocumentLink(document.id, onTask: taskID, linked: false))
    #expect(reopened.item(taskID)?.documentIDs.isEmpty == true)
  }

  @Test func rejectsStaleWriterAndDoesNotImportBytesForMissingTask() async throws {
    let folder = temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: folder) }
    let first = try open(folder)
    let stale = try open(folder)
    #expect(first.createTask(.init(title: "First", note: "")) != nil)
    #expect(stale.createTask(.init(title: "Stale", note: "")) == nil)

    let current = try open(folder)
    let file = try DocumentAttachmentInput(name: "sample.txt", bytes: Data([1, 2, 3]))
    var document = PersonalDocument()
    document.title = "Sample"
    document.attachments = [file.metadata]
    #expect(!(await current.saveDocument(document, importing: [file], linkingTaskID: "missing")))
    #expect(current.document(document.id) == nil)
    #expect(throws: PersonalWorkError.self) {
      try PersonalWorkDatabase(in: folder).data(for: file.metadata.id)
    }
  }

  @Test func clearsWorkAndAttachmentsAcrossRelaunch() async throws {
    let folder = temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = try open(folder)
    var doc = PersonalDocument()
    doc.title = "Sample"
    let file = try DocumentAttachmentInput(name: "sample.txt", bytes: Data([1]))
    doc.attachments = [file.metadata]
    #expect(await store.saveDocument(doc, importing: [file]))
    let id = try #require(store.createTask(.init(title: "Sample", note: "")))
    #expect(store.setDocumentLink(doc.id, onTask: id, linked: true))
    #expect(await store.clearPersonalWork())
    let reopened = try open(folder)
    #expect(reopened.documents.isEmpty)
    #expect(reopened.item(id) == nil)
    #expect(throws: PersonalWorkError.self) {
      try PersonalWorkDatabase(in: folder).data(for: file.metadata.id)
    }
  }

  @Test func retryingAnOldTaskEditPreservesANewerSave() throws {
    let folder = temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: folder) }
    let first = try open(folder)
    let taskID = try #require(first.createTask(.init(title: "Original", note: "")))
    let second = try open(folder)
    let original = try #require(second.item(taskID))
    #expect(first.editTask(original, fields: .init(title: "Newer edit", note: "")))
    #expect(
      !second.editTask(
        original, fields: .init(title: "Old editor", note: "")))
    #expect(
      !second.editTask(
        original, fields: .init(title: "Old editor", note: "")))
    #expect(try open(folder).item(taskID)?.customTitle == "Newer edit")
  }

  @Test func clearingAnInboxTaskNoteSurvivesRelaunch() throws {
    let folder = temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = try PrototypeStore(personalPersistence: PersonalWorkDatabase(in: folder))
    let id = try #require(store.taskFromInbox("spending-finding"))
    #expect(
      store.editTask(
        try #require(store.item(id)), fields: .init(title: "Review spending", note: "")))
    let reopened = try open(folder)
    let task = try #require(reopened.item(id))
    #expect(task.customSummary?.isEmpty == true)
  }

  @Test func legacyDocumentSnapshotLoadsAsArtifactAndKeepsTaskLinks() async throws {
    let folder = temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: folder) }
    _ = try PersonalWorkDatabase(in: folder)
    let documentID = UUID()
    let revision = UUID()
    let updated = Date(timeIntervalSinceReferenceDate: 200)
    let snapshot: [String: Any] = [
      "revision": revision.uuidString,
      "tasks": [],
      "removedFixtureTaskIDs": [],
      "projects": [],
      "documents": [
        [
          "id": documentID.uuidString,
          "title": "Legacy checklist",
          "body": "Posted amount",
          "updatedAt": updated,
          "attachments": [],
          "linkedDocumentIDs": [],
        ]
      ],
    ]
    let bytes = try PropertyListSerialization.data(
      fromPropertyList: snapshot, format: .binary, options: 0)
    let queue = try DatabaseQueue(
      path: folder.appendingPathComponent("workspace.sqlite").path)
    try await queue.write { connection in
      try connection.execute(
        sql: "INSERT INTO workspace (id, revision, snapshot) VALUES (1, ?, ?)",
        arguments: [revision.uuidString, bytes])
    }
    let store = try open(folder)
    let artifact = try #require(store.document(documentID))
    #expect(artifact.kind == .document)
    #expect(artifact.body == "Posted amount")
    #expect(artifact.tabs.count == 1)
    #expect(artifact.tabs[0].body == "Posted amount")
    let taskID = try #require(store.createTask(.init(title: "Review", note: "")))
    #expect(store.setDocumentLink(documentID, onTask: taskID, linked: true))
    let reopened = try open(folder)
    #expect(reopened.document(documentID)?.title == "Legacy checklist")
    #expect(reopened.item(taskID)?.documentIDs == [documentID])
  }

  @Test func legacyProjectUsesDefaultAppearanceAndPersistsNewAppearance() throws {
    let folder = temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: folder) }
    let id = UUID()
    let legacy = try PropertyListSerialization.data(
      fromPropertyList: ["id": id.uuidString, "title": "Old project", "summary": ""],
      format: .binary, options: 0)
    var project = try PropertyListDecoder().decode(PersonalProject.self, from: legacy)
    #expect(project.icon == .folder)
    #expect(project.tint == .blue)
    let store = try open(folder)
    #expect(store.saveProject(project))
    let original = project
    project.icon = .calendar
    project.tint = .violet
    #expect(store.saveProject(project, replacing: original))
    #expect(try open(folder).project(id) == project)
  }

  private func open(_ folder: URL) throws -> PrototypeStore {
    try PrototypeStore(
      arguments: ["-prototype-scenario", "empty"],
      personalPersistence: PersonalWorkDatabase(in: folder))
  }

  private func temporaryDirectory() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent(
      UUID().uuidString, isDirectory: true)
  }
}
