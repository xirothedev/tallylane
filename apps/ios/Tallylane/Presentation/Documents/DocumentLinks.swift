import SwiftUI
import TallylanePrototype

struct DocumentReference: View {
  @Environment(PrototypeStore.self) private var store
  let id: UUID

  var body: some View {
    if let document = store.document(id) {
      NavigationLink {
        PersonalDocumentDetail(id: id)
      } label: {
        Label(document.title, systemImage: document.kind.symbol)
      }
    } else {
      Label("document.unavailable", systemImage: "doc.badge.minus")
        .foregroundStyle(.secondary)
    }
  }
}

struct TaskDocuments: View {
  @Environment(PrototypeStore.self) private var store
  let task: PrototypeWorkItem
  let onFailure: () -> Void
  @State private var picker: PickerKind?
  @State private var pendingEditor: DocumentEditorRequest?
  @State private var pendingLink: UUID?
  @State private var editor: DocumentEditorRequest?

  private enum PickerKind: String, Identifiable {
    case location, link
    var id: Self { self }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text("navigation.documents").font(.headline).accessibilityAddTraits(.isHeader)
        Spacer()
        Menu("action.add", systemImage: "plus") {
          Button("document.create", systemImage: "doc.badge.plus") { picker = .location }
          Button("document.link", systemImage: "link") { picker = .link }
        }
        .labelStyle(.iconOnly)
        .frame(minWidth: 44, minHeight: 44)
        .accessibilityLabel(Text("document.task.add"))
        .accessibilityIdentifier("task.documents.add")
      }
      ForEach(task.documentIDs, id: \.self) { id in
        HStack {
          DocumentReference(id: id)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
          Button("document.unlink", systemImage: "minus.circle") {
            if store.setDocumentLink(id, onTask: task.id, linked: false) {
              PrototypeHaptics.selection()
            } else {
              PrototypeHaptics.error()
              onFailure()
            }
          }
          .labelStyle(.iconOnly)
          .frame(minWidth: 44, minHeight: 44)
        }
      }
    }
    .fullScreenCover(
      item: $picker,
      onDismiss: {
        if let pendingEditor {
          editor = pendingEditor
          self.pendingEditor = nil
        }
        if let pendingLink {
          self.pendingLink = nil
          if store.setDocumentLink(pendingLink, onTask: task.id, linked: true) {
            PrototypeHaptics.success()
          } else {
            PrototypeHaptics.error()
            onFailure()
          }
        }
      },
      content: { kind in
        DocumentPicker(
          mode: kind == .location ? .location : .link, excluded: Set(task.documentIDs)
        ) {
          switch $0 {
          case .location(let projectID):
            pendingEditor = .init(projectID: projectID, taskID: task.id)
          case .document(let id):
            pendingLink = id
          }
        }
      }
    )
    .sheet(item: $editor) { DocumentEditor(request: $0) }
  }
}
