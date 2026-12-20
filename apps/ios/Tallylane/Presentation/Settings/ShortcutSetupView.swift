import AppIntents
import SwiftUI

struct ShortcutSetupView: View {
  @AppStorage(TestBankShortcutIntent.lastRunKey) private var testedAt = 0.0
  #if DEBUG
    @AppStorage(ShortcutPhotoPilot.preferenceKey) private var shortcutPhotoEnabled = false
  #endif
  var body: some View {
    List {
      #if DEBUG
        Section {
          Toggle("shortcuts.photo.enablePilot", isOn: $shortcutPhotoEnabled)
            .sensoryFeedback(.selection, trigger: shortcutPhotoEnabled)
            .accessibilityIdentifier("shortcuts.photo.enablePilot")
          Text("shortcuts.photo.setup")
        } header: {
          Text("dock.transaction.photo")
        }
      #endif
      Section {
        LabeledContent("shortcuts.setup.bank", value: "MB Bank")
        #if DEBUG
          if #available(iOS 27.0, *) {
            if let template = Bundle.main.url(forResource: "MB Bank", withExtension: "shortcut") {
              ShareLink(item: template) {
                Label("shortcuts.setup.install", systemImage: "plus.circle")
              }
              .accessibilityIdentifier("shortcuts.setup.install")
              Text("shortcuts.setup.enable")
                .font(.footnote)
                .foregroundStyle(.secondary)
            } else {
              Text("shortcuts.setup.templatePending")
                .foregroundStyle(.secondary)
            }
            DisclosureGroup("shortcuts.setup.manual") {
              Text("shortcuts.setup.map")
                .font(.subheadline)
            }
          } else {
            Text("shortcuts.setup.notificationRequires27")
              .foregroundStyle(.secondary)
          }
        #else
          Text("intent.capture.unavailable")
            .foregroundStyle(.secondary)
        #endif
      }
      Section {
        Button(
          "shortcuts.test.run", systemImage: "play.circle", intent: TestBankShortcutIntent()
        )
        .accessibilityIdentifier("shortcuts.test.run")
        ShortcutsLink()
          .accessibilityIdentifier("shortcuts.setup.open")
        if testedAt > 0 {
          LabeledContent("shortcuts.test.complete") {
            Text(
              Date(timeIntervalSince1970: testedAt),
              format: .dateTime.day().month().hour().minute())
          }
          .accessibilityIdentifier("shortcuts.test.complete")
        }
      } header: {
        Text("shortcuts.test.title")
      } footer: {
        #if DEBUG
          Text("shortcuts.setup.testHelp")
        #else
          Text("shortcuts.test.summary")
        #endif
      }
    }
    .listStyle(.insetGrouped)
    .scrollContentBackground(.hidden)
    .modifier(MainPageStyle(title: "shortcuts.setup.title"))
  }
}
