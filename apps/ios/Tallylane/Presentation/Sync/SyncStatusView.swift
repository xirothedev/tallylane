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
          ServerErrorBanner(title: LocalizedStringKey(lastError.messageKey))
          if model.isConfigured {
            Button("server.retry") {
              Task {
                await model.refresh()
                if model.lastError == nil {
                  ServerActionFeedback.success(locale.appString("sync.server.refreshed"))
                } else {
                  ServerActionFeedback.failure()
                }
              }
            }
            .disabled(model.isRefreshing)
            .accessibilityIdentifier("sync.server.retry")
          }
        }
        if model.isShowingStaleCache || (!model.isConfigured && totalRecords > 0) {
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
              ServerActionFeedback.success(locale.appString("sync.server.refreshed"))
            } else if model.lastError != .notConfigured {
              ServerActionFeedback.failure()
            }
          }
        }
        .disabled(!model.isConfigured || model.isRefreshing)
        .accessibilityIdentifier("sync.server.refresh")
        Button("sync.server.invalidate", role: .destructive) {
          model.invalidateServerCache()
          if model.lastError != nil {
            ServerActionFeedback.failure()
            return
          }
          ServerActionFeedback.success(locale.appString("sync.server.invalidated"))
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
