import AppIntents
import SwiftUI

struct ShortcutSetupView: View {
  @AppStorage(TestBankShortcutIntent.lastRunKey) private var testedAt = 0.0
  var body: some View {
    List {
      Section {
        LabeledContent("shortcuts.setup.bank", value: "MB Bank")
        #if DEBUG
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
