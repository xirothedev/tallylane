import SwiftUI

struct PendingCapturesView: View {
  @Environment(\.scenePhase) private var scenePhase
  @Environment(LocalDiagnostics.self) private var diagnostics
  @State private var captures: [PendingCapture]?
  @State private var readError: PendingCaptureStore.StoreError?
  @State private var refreshID = UUID()
  @State private var showingDeleteAll = false
  @State private var deleting = false
  @State private var deleteFailed = false

  var body: some View {
    List {
      if let captures, !captures.isEmpty {
        ForEach(captures.reversed()) { capture in
          NavigationLink {
            PendingCaptureDetail(capture: capture) { remaining in
              refreshID = UUID()
              self.captures = remaining
              readError = nil
            }
          } label: {
            CompactRow(
              symbol: "tray.and.arrow.down", symbolColor: PrototypeTheme.secondaryText,
              showsDisclosure: true
            ) {
              VStack(alignment: .leading, spacing: Metrics.gapTight) {
                CaptureTitle(capture: capture)
                  .font(.subheadline.weight(.semibold))
                  .modifier(CompactRowText())
                Text(capture.receivedAt, format: .dateTime.day().month().hour().minute())
                  .font(.footnote).foregroundStyle(PrototypeTheme.secondaryText)
              }
            }
          }
          .modifier(GroupedRowInsets())
          .accessibilityIdentifier("captures.row")
        }
      } else if let readError {
        ContentUnavailableView(
          readError == .damaged ? "captures.damaged" : "captures.unavailable",
          systemImage: "exclamationmark.triangle")
        Button("captures.retry") { Task { await refresh() } }
      } else if captures != nil {
        ContentUnavailableView("captures.empty", systemImage: "tray")
          .accessibilityIdentifier("captures.empty")
      } else {
        ProgressView()
      }

      if captures?.isEmpty == false || readError == .damaged {
        Section {
          Button("captures.deleteAll", role: .destructive) { showingDeleteAll = true }
            .accessibilityIdentifier("captures.deleteAll")
        }
      }
    }
    .groupedListStyle()
    .disabled(deleting)
    .navigationLinkIndicatorVisibility(.hidden)
    .modifier(MainPageStyle(title: "captures.title", opensFromPage: true))
    .task(id: scenePhase) {
      if scenePhase == .active { await refresh() }
    }
    .refreshable { await refresh() }
    .confirmationDialog(
      "captures.confirmAll", isPresented: $showingDeleteAll, titleVisibility: .visible
    ) {
      Button("captures.deleteAll", role: .destructive) {
        PrototypeHaptics.warning()
        Task { await deleteAll() }
      }
      .accessibilityIdentifier("captures.confirmDeleteAll")
      Button("action.cancel", role: .cancel) {}
    }
    .alert("captures.deleteFailed", isPresented: $deleteFailed) {
      Button("action.close", role: .cancel) {}
    }
  }

  private func refresh() async {
    guard !deleting else { return }
    let id = UUID()
    refreshID = id
    do {
      let base = try PendingCaptureStore.defaultBase()
      let records = try await PendingCaptureStore.shared.readAll(in: base)
      guard !Task.isCancelled, !deleting, refreshID == id else { return }
      captures = records
      readError = nil
      diagnostics.record(.captureListLoaded)
    } catch {
      guard !Task.isCancelled, !deleting, refreshID == id else { return }
      captures = nil
      readError = (error as? PendingCaptureStore.StoreError) ?? .unavailable
      diagnostics.record(readError == .damaged ? .captureListDamaged : .captureListFailed)
    }
  }

  private func deleteAll() async {
    guard !deleting else { return }
    deleting = true
    do {
      let base = try PendingCaptureStore.defaultBase()
      try await PendingCaptureStore.shared.deleteAll(in: base)
      diagnostics.record(.capturesDeleted)
      deleting = false
      await refresh()
    } catch {
      deleting = false
      deleteFailed = true
      diagnostics.record(.captureDeleteFailed)
    }
  }
}

private struct CaptureTitle: View {
  let capture: PendingCapture

  var body: some View {
    if capture.title.isEmpty {
      Text("captures.item")
    } else {
      Text(verbatim: capture.title)
    }
  }
}

private struct PendingCaptureDetail: View {
  @Environment(\.dismiss) private var dismiss
  @Environment(\.locale) private var locale
  @Environment(LocalDiagnostics.self) private var diagnostics
  let capture: PendingCapture
  let onDelete: ([PendingCapture]) -> Void
  @State private var confirmingDelete = false
  @State private var deleting = false
  @State private var deleteFailed = false

  var body: some View {
    List {
      Section {
        LabeledContent("intent.capture.field.received") {
          Text(capture.receivedAt, format: .dateTime.day().month().year().hour().minute())
        }
        if let app = capture.appName, !app.isEmpty {
          LabeledContent("intent.capture.field.app") { Text(verbatim: app) }
        }
      }
      Section("intent.capture.field.body") {
        CaptureTitle(capture: capture).font(.headline)
        if let subtitle = capture.subtitle, !subtitle.isEmpty {
          Text(verbatim: subtitle).foregroundStyle(PrototypeTheme.secondaryText)
        }
        Text(verbatim: capture.body)
          .accessibilityIdentifier("captures.body")
      }
      if let reading {
        let movement = reading.reading.movement
        Section("captures.extracted") {
          if reading.source == .mbBank {
            LabeledContent("shortcuts.setup.bank", value: "MB Bank")
          }
          LabeledContent(
            movement.direction == .inflow ? "entry.direction.inflow" : "entry.direction.outflow"
          ) {
            Text(
              MinorUnitText.string(
                minorUnits: movement.amount.minorUnits,
                currencyCode: movement.amount.currencyCode, locale: locale)
            )
            .monospacedDigit()
            .accessibilityIdentifier("captures.amount")
          }
          if let components = reading.reading.occurredAt,
            let day = components.day, let month = components.month,
            let hour = components.hour, let minute = components.minute
          {
            LabeledContent("captures.occurredAt") {
              let time = String(format: "%02d:%02d", hour, minute)
              let date = components.year.map { "\(day)/\(month)/\($0)" } ?? "\(day)/\(month)"
              Text(verbatim: "\(time) · \(date)")
            }
          }
          if let hint = reading.reading.accountHint {
            LabeledContent("entry.account", value: hint)
          }
          if let balance = movement.balance {
            LabeledContent("captures.balance") {
              Text(
                MinorUnitText.string(
                  minorUnits: balance.minorUnits, currencyCode: balance.currencyCode, locale: locale
                )
              )
              .monospacedDigit()
            }
          }
          if let counterparty = reading.counterparty {
            LabeledContent("captures.counterparty", value: counterparty)
          }
          if let detail = reading.detail {
            LabeledContent("captures.memo", value: detail)
          }
        }
      }
      Section {
        Button("captures.delete", role: .destructive) { confirmingDelete = true }
          .accessibilityIdentifier("captures.delete")
      }
    }
    .groupedListStyle()
    .disabled(deleting)
    .modifier(MainPageStyle(title: "captures.item", opensFromPage: true))
    .privacySensitive()
    .confirmationDialog(
      "captures.confirm", isPresented: $confirmingDelete, titleVisibility: .visible
    ) {
      Button("captures.delete", role: .destructive) {
        PrototypeHaptics.warning()
        Task { await delete() }
      }
      .accessibilityIdentifier("captures.confirmDelete")
      Button("action.cancel", role: .cancel) {}
    }
    .alert("captures.deleteFailed", isPresented: $deleteFailed) {
      Button("action.close", role: .cancel) {}
    }
  }

  private var reading: NotificationInput.Draft? {
    try? NotificationIntake.read(capture)
  }

  private func delete() async {
    guard !deleting else { return }
    deleting = true
    defer { deleting = false }
    do {
      let base = try PendingCaptureStore.defaultBase()
      let remaining = try await PendingCaptureStore.shared.remove(id: capture.id, in: base)
      diagnostics.record(.captureDeleted)
      dismiss()
      onDelete(remaining)
    } catch {
      deleteFailed = true
      diagnostics.record(.captureDeleteFailed)
    }
  }
}
