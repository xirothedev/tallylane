import SwiftUI

struct SyncStatusView: View {
  @Environment(\.locale) private var locale
  @State private var model = AccountDataSyncModel.live()

  private var totalRecords: Int {
    model.totalRecordCount
  }

  var body: some View {
    List {
      Section {
        Text("sync.server.body")
          .font(.footnote)
          .foregroundStyle(.secondary)
        if model.isRefreshing {
          ServerLoadingRow()
        }
        if !model.isConfigured && totalRecords == 0 {
          Text("sync.server.notConfigured")
            .foregroundStyle(.secondary)
        }
        if let lastError = model.lastError, lastError != .notConfigured {
          ServerErrorBanner(messageKey: lastError.messageKey)
          if model.isConfigured {
            Button("server.retry") {
              Task {
                await model.refresh()
                if model.lastError == nil {
                  PrototypeHaptics.success()
                  AccessibilityNotification.Announcement(locale.appString("sync.server.refreshed"))
                    .post()
                } else {
                  PrototypeHaptics.error()
                }
              }
            }
            .disabled(model.isRefreshing)
            .accessibilityIdentifier("sync.server.retry")
          }
        }
        if model.usingCachedData || (!model.isConfigured && totalRecords > 0) {
          ServerCachedBanner(title: "sync.server.cached")
            .accessibilityIdentifier("sync.server.cached")
        }
        LabeledContent("sync.server.lastSynced") {
          if let date = model.lastSyncedAt {
            Text(date, format: .dateTime.day().month(.abbreviated).hour().minute())
          } else {
            Text("sync.server.never")
          }
        }
        .accessibilityIdentifier("sync.server.lastSynced")
        Button("sync.server.refresh") {
          Task {
            await model.refresh()
            if model.lastError == nil {
              PrototypeHaptics.success()
              AccessibilityNotification.Announcement(locale.appString("sync.server.refreshed"))
                .post()
            } else if model.lastError != .notConfigured {
              PrototypeHaptics.error()
            }
          }
        }
        .disabled(!model.isConfigured || model.isRefreshing)
        .accessibilityIdentifier("sync.server.refresh")
        Button("sync.server.invalidate", role: .destructive) {
          model.invalidateAll()
          PrototypeHaptics.success()
          AccessibilityNotification.Announcement(locale.appString("sync.server.invalidated")).post()
          if model.isConfigured {
            Task { await model.refresh() }
          }
        }
        .disabled(model.isRefreshing)
        .accessibilityIdentifier("sync.server.invalidate")
      } header: {
        Text("sync.server.title")
      } footer: {
        Text("sync.server.footer")
      }

      Section {
        ForEach(AccountDataType.allCases, id: \.self) { kind in
          LabeledContent {
            Text(verbatim: "\(model.records(for: kind).count)")
              .monospacedDigit()
          } label: {
            Text(LocalizedStringKey(kind.titleKey))
          }
          .accessibilityIdentifier("sync.server.kind.\(kind.rawValue)")
        }
      } header: {
        Text("sync.server.records")
      }
    }
    .listStyle(.insetGrouped)
    .scrollContentBackground(.hidden)
    .accessibilityIdentifier("sync.content")
    .modifier(MainPageStyle(title: "navigation.sync"))
    .task {
      model.loadCache()
      await model.refresh()
    }
    .refreshable { await model.refresh() }
  }
}
