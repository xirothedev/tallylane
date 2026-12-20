import SwiftUI
import TallylanePrototype

struct DocumentPicker: View {
  @Environment(\.locale) private var locale
  enum Mode { case location, link }
  enum Selection {
    case location(UUID?)
    case document(UUID)
  }

  @Environment(\.dismiss) private var dismiss
  @Environment(PrototypeStore.self) private var store
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @FocusState private var searching: Bool
  var mode: Mode
  var excluded: Set<UUID> = []
  let onSelect: (Selection) -> Void
  @State private var query = ""
  @State private var contentHeight: CGFloat = 300

  private var needle: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
  private var title: LocalizedStringKey {
    mode == .location ? "document.location.title" : "document.link"
  }
  private var prompt: LocalizedStringKey {
    mode == .location ? "document.location.search" : "document.search"
  }

  var body: some View {
    GeometryReader { geometry in
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          header
          searchField
          switch mode {
          case .location: locations
          case .link: documents
          }
        }
        .padding(18)
        .onGeometryChange(for: CGFloat.self) {
          $0.size.height
        } action: {
          contentHeight = $0
        }
      }
      .scrollBounceBehavior(.basedOnSize)
      .scrollDismissesKeyboard(.interactively)
      .frame(maxWidth: 464)
      .frame(height: min(contentHeight, 500, max(0, geometry.size.height - 24)))
      .background(.regularMaterial, in: .rect(cornerRadius: 28))
      .overlay {
        RoundedRectangle(cornerRadius: 28, style: .continuous)
          .strokeBorder(Color.primary.opacity(0.06))
          .allowsHitTesting(false)
          .accessibilityHidden(true)
      }
      .shadow(color: .black.opacity(0.16), radius: 28, y: 10)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .padding(.horizontal, 20)
    }
    .background {
      (reduceTransparency ? PrototypeTheme.canvas : Color.black.opacity(0.28))
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
    .presentationBackground(.clear)
    .accessibilityAction(.escape) { dismiss() }
  }

  private var header: some View {
    HStack(alignment: .top, spacing: 12) {
      Text(title)
        .font(.title3.weight(.semibold))
        .accessibilityAddTraits(.isHeader)
        .padding(.top, 8)
      Spacer(minLength: 0)
      Button(role: .cancel) {
        dismiss()
      } label: {
        Image(systemName: "xmark")
          .font(.body.weight(.semibold))
          .foregroundStyle(PrototypeTheme.secondaryText)
          .frame(width: 36, height: 36)
          .background(PrototypeTheme.raised, in: Circle())
          .overlay { Circle().strokeBorder(PrototypeTheme.separator, lineWidth: 1) }
          .frame(width: 44, height: 44)
          .contentShape(Circle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(Text("action.close"))
      .accessibilityIdentifier("document.picker.close")
    }
  }

  private var searchField: some View {
    HStack(spacing: 10) {
      Image(systemName: "magnifyingglass")
        .foregroundStyle(PrototypeTheme.secondaryText)
        .accessibilityHidden(true)
      TextField(prompt, text: $query)
        .textFieldStyle(.plain)
        .focused($searching)
        .submitLabel(.search)
        .onSubmit { searching = false }
        .accessibilityIdentifier("document.picker.search")
      if !query.isEmpty {
        Button("search.clear", systemImage: "xmark.circle.fill") {
          query = ""
          searching = true
        }
        .labelStyle(.iconOnly)
        .foregroundStyle(PrototypeTheme.secondaryText)
        .frame(width: 44, height: 44)
        .buttonStyle(.plain)
      }
    }
    .padding(.horizontal, 12)
    .frame(minHeight: 48)
    .background(.quaternary, in: Capsule())
  }

  @ViewBuilder private var locations: some View {
    let personalTitle = locale.appString("document.list.personal")
    let showPersonal = needle.isEmpty || personalTitle.localizedStandardContains(needle)
    let projects = store.projects.filter {
      needle.isEmpty || $0.title.localizedStandardContains(needle)
    }
    if showPersonal {
      VStack(alignment: .leading, spacing: 4) {
        sectionTitle("document.location.personalSection")
        row(.location(nil)) {
          Label {
            Text(personalTitle)
          } icon: {
            destinationIcon("person.crop.circle", color: PrototypeTheme.accent)
          }
        }
        .accessibilityIdentifier("document.location.personal")
      }
    }
    if !projects.isEmpty {
      VStack(alignment: .leading, spacing: 4) {
        sectionTitle("project.list")
        ForEach(projects) { project in
          row(.location(project.id)) { ProjectLabel(project: project) }
            .accessibilityIdentifier("document.location.project.\(project.id)")
        }
      }
    }
    if !showPersonal && projects.isEmpty {
      empty("document.location.empty")
    }
  }

  private var documents: some View {
    let matches = store.documents.filter {
      !excluded.contains($0.id)
        && (needle.isEmpty || $0.title.localizedStandardContains(needle)
          || store.project($0.projectID)?.title.localizedStandardContains(needle) == true)
    }
    return VStack(alignment: .leading, spacing: 4) {
      if matches.isEmpty {
        empty("document.search.empty")
      } else {
        sectionTitle("navigation.documents")
        ForEach(matches) { document in
          let project = store.project(document.projectID)
          row(.document(document.id)) {
            Label {
              VStack(alignment: .leading, spacing: 3) {
                Text(document.title)
                if let project {
                  Text(project.title).font(.caption).foregroundStyle(PrototypeTheme.secondaryText)
                }
              }
            } icon: {
              destinationIcon("doc.text", color: project?.tint.color ?? PrototypeTheme.accent)
            }
          }
          .accessibilityIdentifier("document.link.result.\(document.id)")
        }
      }
    }
  }

  private func sectionTitle(_ title: LocalizedStringKey) -> some View {
    Text(title)
      .font(.footnote.weight(.semibold))
      .foregroundStyle(PrototypeTheme.secondaryText)
      .accessibilityAddTraits(.isHeader)
      .padding(.horizontal, 10)
  }

  private func empty(_ title: LocalizedStringKey) -> some View {
    Text(title)
      .foregroundStyle(PrototypeTheme.secondaryText)
      .frame(maxWidth: .infinity)
      .padding(.vertical, 18)
  }

  private func destinationIcon(_ symbol: String, color: Color) -> some View {
    Image(systemName: symbol)
      .foregroundStyle(color)
      .accessibilityHidden(true)
  }

  private func row<Title: View>(_ selection: Selection, @ViewBuilder title: () -> Title)
    -> some View
  {
    Button {
      onSelect(selection)
      dismiss()
    } label: {
      HStack {
        title()
        Spacer(minLength: 4)
        Image(systemName: "chevron.forward")
          .font(.caption.weight(.semibold))
          .foregroundStyle(PrototypeTheme.secondaryText)
          .opacity(0.9)
          .accessibilityHidden(true)
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 8)
      .frame(minHeight: 48)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }
}
