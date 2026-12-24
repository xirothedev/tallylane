#if DEBUG
  import Accessibility
  import PhotosUI
  import SwiftUI

  extension SyntheticManualEntryView {
    /// The filtered-to-drafts screen opened by the derived Work item.
    @ViewBuilder var draftsOnlySection: some View {
      Section {
        Text("entry.drafts.work.summary").font(.footnote).foregroundStyle(.secondary)
      } header: {
        Text("entry.drafts.work.item")
      }
      if store.drafts.isEmpty {
        Section {
          Text("entry.drafts.empty")
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("entry.drafts.empty")
        }
      } else {
        Section("entry.drafts.inbox.title") {
          ForEach(store.drafts) { record in
            Button {
              loadDraft(record)
              draftsOnly = false
            } label: {
              draftRow(record)
            }
            .accessibilityLabel(draftAccessibilityLabel(record.draft))
            .accessibilityIdentifier("entry.draft.open.\(record.id.uuidString)")
            .swipeActions(allowsFullSwipe: false) {
              Button("transaction.draft.delete", systemImage: "trash", role: .destructive) {
                deletingDraft = record
              }
            }
          }
        }
      }
      Section {
        Button("entry.drafts.new") { draftsOnly = false }
          .accessibilityIdentifier("entry.drafts.new")
      }
    }

    func draftRow(_ record: SyntheticManualEntry.DraftRecord) -> some View {
      VStack(alignment: .leading, spacing: 2) {
        Text("entry.drafts.inbox.item")
          .foregroundStyle(.primary)
        Text(draftSummary(record.draft))
          .font(.footnote)
          .foregroundStyle(.secondary)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }

    var draftItemsSection: some View {
      Group {
        if store.hasDraftWorkItem {
          Section("entry.drafts.work.title") {
            Label {
              VStack(alignment: .leading, spacing: 2) {
                Text("entry.drafts.work.item")
                Text("entry.drafts.work.summary").font(.footnote).foregroundStyle(.secondary)
              }
            } icon: {
              Image(systemName: "tray.full")
            }
            .accessibilityIdentifier("entry.drafts.workItem")
          }
          Section("entry.drafts.inbox.title") {
            ForEach(store.drafts) { record in
              Button {
                loadDraft(record)
              } label: {
                draftRow(record)
              }
              .accessibilityLabel(draftAccessibilityLabel(record.draft))
              .accessibilityIdentifier("entry.draft.open.\(record.id.uuidString)")
            }
          }
        }
      }
    }

    var debugRecordsSection: some View {
      Group {
        #if DEBUG
          if ProcessInfo.processInfo.arguments.contains("-debug-source-trace") {
            Section("entry.debug.trace") {
              let traceText = store.sourceTrace.joined(separator: "|")
              Text(traceText)
                .font(.caption2)
                .accessibilityIdentifier("entry.debug.sourceTrace")
                .accessibilityLabel(traceText)
                .accessibilityValue(traceText)
            }
          }
        #endif
        if !store.records.isEmpty {
          Section("entry.debug.records.title") {
            ForEach(store.records) { record in
              VStack(alignment: .leading, spacing: 2) {
                Text(recordDebugSummary(record))
                  .font(.footnote)
                  .accessibilityIdentifier("debug.record.\(record.id.uuidString)")
                Text(record.possibleDuplicateOf.map(\.uuidString).joined(separator: ","))
                  .font(.caption2)
                  .foregroundStyle(.secondary)
                  .accessibilityIdentifier("debug.record.links.\(record.id.uuidString)")
              }
            }
          }
        }
      }
    }

  }

#endif
