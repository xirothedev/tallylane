import SwiftUI

struct SyncStatusView: View {
  @State private var model = AccountDataSyncModel.live()

  private var totalRecords: Int {
    model.recordsByKind.values.reduce(0) { $0 + $1.count }
  }

  var body: some View {
    List {
      Section {
        Text("sync.server.body")
          .font(.footnote)
          .foregroundStyle(.secondary)
        if model.isRefreshing {
          HStack(spacing: 8) {
            ProgressView()
            Text("server.loading")
              .foregroundStyle(.secondary)
          }
        }
        if !model.isConfigured && totalRecords == 0 {
          Text("sync.server.notConfigured")
            .foregroundStyle(.secondary)
        }
        if let lastError = model.lastError, lastError != .notConfigured {
          Label {
            Text(LocalizedStringKey(lastError.messageKey))
          } icon: {
            Image(systemName: "exclamationmark.triangle")
          }
          .font(.footnote)
          .foregroundStyle(.orange)
          if model.isConfigured {
            Button("server.retry") {
              Task { await model.refresh() }
            }
            .disabled(model.isRefreshing)
            .accessibilityIdentifier("sync.server.retry")
          }
        }
        if model.usingCachedData || (!model.isConfigured && totalRecords > 0) {
          Label("sync.server.cached", systemImage: "wifi.slash")
            .font(.footnote)
            .foregroundStyle(.secondary)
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
          Task { await model.refresh() }
        }
        .disabled(!model.isConfigured || model.isRefreshing)
        .accessibilityIdentifier("sync.server.refresh")
        Button("sync.server.invalidate", role: .destructive) {
          model.invalidate()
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
