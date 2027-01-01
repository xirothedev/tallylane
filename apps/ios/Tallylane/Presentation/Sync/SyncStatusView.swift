import SwiftUI

struct SyncStatusView: View {
  @Environment(\.locale) private var locale
  @State private var model = AccountDataSyncModel.live()
  @State private var confirmingReload = false

  private var totalRecords: Int {
    model.totalRecordCount
  }

  var body: some View {
    List {
      Section {
        Text("sync.server.body")
          .font(.footnote)
          .foregroundStyle(PrototypeTheme.secondaryText)
        if model.isRefreshing {
          ServerLoadingRow()
        }
        if !model.isConfigured && totalRecords == 0 {
          Text("sync.server.notConfigured")
            .foregroundStyle(PrototypeTheme.secondaryText)
        }
        if let lastError = model.lastError, lastError != .notConfigured {
          ServerErrorBanner(title: LocalizedStringKey(lastError.messageKey))
          if model.isConfigured {
            Button("server.retry") {
              Task {
                await model.refresh()
                if model.lastError == nil, !model.isIncomplete {
                  ServerActionFeedback.success(locale.appString("sync.server.refreshed"))
                } else if model.lastError != nil {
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
        if model.isIncomplete {
          Text("sync.server.incomplete")
            .font(.footnote)
            .foregroundStyle(PrototypeTheme.secondaryText)
            .accessibilityIdentifier("sync.server.incomplete")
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
            if model.lastError == nil, !model.isIncomplete {
              ServerActionFeedback.success(locale.appString("sync.server.refreshed"))
            } else if let error = model.lastError, error != .notConfigured {
              ServerActionFeedback.failure()
            }
          }
        }
        .disabled(!model.isConfigured || model.isRefreshing)
        .accessibilityIdentifier("sync.server.refresh")
        Button("sync.server.invalidate", role: .destructive) {
          confirmingReload = true
        }
        // Clearing the saved copy without a way to load it again would leave nothing to show.
        .disabled(!model.isConfigured || model.isRefreshing || model.lastError == .unavailable)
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
    .groupedListStyle()
    .accessibilityIdentifier("sync.content")
    .modifier(MainPageStyle(title: "navigation.sync", opensFromPage: true))
    .confirmationDialog(
      "sync.server.invalidate.confirm", isPresented: $confirmingReload, titleVisibility: .visible
    ) {
      Button("sync.server.invalidate", role: .destructive, action: reload)
        .accessibilityIdentifier("sync.server.invalidate.confirm")
      Button("action.cancel", role: .cancel) {}
    } message: {
      Text("sync.server.invalidate.message")
    }
    .task {
      model.loadCache()
      await model.refresh()
    }
    .refreshable { await model.refresh() }
  }

  private func reload() {
    model.invalidateServerCache()
    if model.lastError != nil {
      ServerActionFeedback.failure()
      return
    }
    ServerActionFeedback.success(locale.appString("sync.server.invalidated"))
    Task { await model.refresh() }
  }
}
