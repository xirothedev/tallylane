import SwiftUI
import TallylanePrototype

struct SettingsView: View {
  @Environment(PrototypeStore.self) private var store
  @State private var unavailableDeletion = false

  var body: some View {
    List {
      Section {
        Text("settings.account.body")
          .font(.subheadline)
          .foregroundStyle(PrototypeTheme.secondaryText)
          .accessibilityIdentifier("settings.account")
      } header: {
        Text("settings.account.title")
          .font(.footnote)
          .foregroundStyle(PrototypeTheme.secondaryText)
      }
      Section {
        ForEach(PrototypeAppearance.allCases, id: \.self) { appearance in
          Button {
            store.appearance = appearance
          } label: {
            HStack(spacing: 12) {
              Image(systemName: store.appearance == appearance ? "checkmark" : "circle")
              Text(LocalizedStringKey(appearance.titleKey))
                .fixedSize(horizontal: false, vertical: true)
              Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
          }
          .accessibilityAddTraits(store.appearance == appearance ? .isSelected : [])
          .accessibilityIdentifier("settings.appearance.\(appearance.rawValue)")
        }
      } header: {
        Text("settings.appearance")
          .font(.footnote)
          .foregroundStyle(PrototypeTheme.secondaryText)
      }
      Section {
        Button {
          unavailableDeletion = true
        } label: {
          Text("settings.deletion.history")
            .font(.body)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("settings.deletion.history")
        Button {
          unavailableDeletion = true
        } label: {
          Text("settings.deletion.memory")
            .font(.body)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("settings.deletion.memory")
      } header: {
        Text("settings.deletion.title")
          .font(.footnote)
          .foregroundStyle(PrototypeTheme.secondaryText)
      }
    }
    .listStyle(.insetGrouped)
    .scrollContentBackground(.hidden)
    .accessibilityIdentifier("settings.content")
    .modifier(MainPageStyle(title: "navigation.settings"))
    .confirmationDialog(
      "settings.deletion.unavailable", isPresented: $unavailableDeletion, titleVisibility: .visible
    ) {
      Button("action.close", role: .cancel) {}
    } message: {
      Text("settings.deletion.unavailable.body")
    }
  }
}
