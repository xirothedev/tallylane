import SwiftUI

#if os(iOS) && DEBUG
  import Foundation

  @MainActor
  struct ContentView: View {
    @State private var store: ProbeProtectedStore?
    @State private var snapshot: ProbeSnapshot?
    @State private var statusKey = "probe.status.initial"
    @State private var snapshotUnavailable = false
    @State private var busy = false
    @State private var checkingPending = false
    @State private var pendingObservation: Bool?
    @State private var pendingCheckedAt: Date?
    @State private var claim: ProbeProtectedClaim?
    @State private var claimStatusKey = "probe.claimInitial"
    @State private var captureCount: Int?
    @State private var captureUnavailable = false

    var body: some View {
      NavigationStack {
        List {
          Section {
            Text("probe.synthetic")
            Text("probe.systemTiming").foregroundStyle(.secondary)
          }
          Section("probe.controls") {
            Button("probe.checkPending") { checkPending() }
              .disabled(checkingPending)
            if store == nil {
              Button("probe.create") { prepare(create: true) }
                .disabled(busy)
              Button("probe.open") { prepare(create: false) }
                .disabled(busy)
            } else {
              Button("probe.schedule") {}
                .disabled(true)
              Text("probe.schedulingUnavailable").foregroundStyle(.secondary)
              Button("probe.refresh") { refresh() }
                .disabled(busy)
            }
          }
          Section("probe.status") {
            Text(LocalizedStringKey(statusKey))
            if snapshotUnavailable { Text("probe.snapshotUnavailable") }
            if snapshot?.hasStagedIntent == true { Text("probe.staged") }
          }
          Section("probe.claimSection") {
            if claim == nil {
              Button("probe.claimCreate") { prepareClaim(create: true) }.disabled(busy)
              Button("probe.claimOpen") { prepareClaim(create: false) }.disabled(busy)
            } else {
              Button("probe.claimRefresh") { refreshClaim() }.disabled(busy)
            }
            Text(LocalizedStringKey(claimStatusKey))
            Text("probe.claimCaveat").foregroundStyle(.secondary)
          }
          Section("probe.pendingSection") {
            if checkingPending { Text("probe.checkingPending") }
            if let pendingObservation, let pendingCheckedAt {
              Text(LocalizedStringKey(pendingObservation ? "probe.pendingYes" : "probe.pendingNo"))
              Text(
                pendingCheckedAt, format: .dateTime.year().month().day().hour().minute().second()
              )
              .foregroundStyle(.secondary)
              Text("probe.pendingCaveat").foregroundStyle(.secondary)
            } else if !checkingPending {
              Text("probe.pendingNotChecked")
            }
          }
          Section("probe.observations") {
            if let snapshot {
              if snapshot.observations.isEmpty {
                Text("probe.none")
              } else {
                ForEach(snapshot.observations) { observation in
                  VStack(alignment: .leading, spacing: 4) {
                    Text("probe.invoked")
                    Text(
                      Date(timeIntervalSince1970: TimeInterval(observation.invokedAt)),
                      format: .dateTime.year().month().day().hour().minute().second()
                    )
                    .foregroundStyle(.secondary)
                    if let completedAt = observation.completedAt {
                      Text("probe.resultSaved")
                      Text(
                        Date(timeIntervalSince1970: TimeInterval(completedAt)),
                        format: .dateTime.year().month().day().hour().minute().second()
                      )
                      .foregroundStyle(.secondary)
                    } else {
                      Text("probe.resultMissing").foregroundStyle(.secondary)
                    }
                  }
                }
              }
            } else {
              Text("probe.noSnapshot")
            }
          }
          Section("probe.captureSection") {
            Text("probe.captureCaveat").foregroundStyle(.secondary)
            if captureUnavailable {
              Text("probe.captureUnavailable")
            } else if let captureCount {
              Text("probe.captureCount \(captureCount)")
            } else {
              Text("probe.captureEmpty")
            }
            Button("probe.captureRefresh") { refreshCaptures() }
              .disabled(busy)
            Button("probe.captureDelete", role: .destructive) { deleteCaptures() }
              .disabled(busy || (captureCount ?? 0) == 0)
          }
        }
        .navigationTitle("probe.title")
      }
    }

    private func prepare(create: Bool) {
      guard !busy else { return }
      busy = true
      Task {
        defer { busy = false }
        do {
          let loaded = try await Task.detached(priority: .utility) {
            let base = try FileManager.default.url(
              for: .applicationSupportDirectory, in: .userDomainMask,
              appropriateFor: nil, create: create)
            return try create ? ProbeRegistry.create(in: base) : ProbeRegistry.open(in: base)
          }.value
          let current = try await Task.detached(priority: .utility) {
            try ProbeSnapshot.read(from: loaded)
          }.value
          store = loaded
          snapshot = current
          snapshotUnavailable = false
          statusKey = "probe.status.ready"
        } catch {
          statusKey = "probe.status.storageError"
        }
      }
    }

    private func checkPending() {
      guard !checkingPending else { return }
      checkingPending = true
      pendingObservation = nil
      pendingCheckedAt = nil
      Task {
        let observed = await ProbeSystemScheduler.hasPending()
        pendingObservation = observed
        pendingCheckedAt = Date()
        checkingPending = false
      }
    }

    private func prepareClaim(create: Bool) {
      guard !busy else { return }
      busy = true
      Task {
        defer { busy = false }
        do {
          let (loaded, used) = try await Task.detached(priority: .utility) {
            let base = try FileManager.default.url(
              for: .applicationSupportDirectory, in: .userDomainMask,
              appropriateFor: nil, create: create)
            let loaded =
              try create ? ProbeClaimRegistry.create(in: base) : ProbeClaimRegistry.open(in: base)
            return (loaded, try loaded.claimedID() != nil)
          }.value
          claim = loaded
          claimStatusKey = used ? "probe.claimUsed" : "probe.claimUnused"
        } catch {
          claimStatusKey = "probe.claimUnavailable"
        }
      }
    }

    private func refreshClaim() {
      guard !busy, let claim else { return }
      busy = true
      Task {
        defer { busy = false }
        do {
          let used = try await Task.detached(priority: .utility) { try claim.claimedID() != nil }
            .value
          claimStatusKey = used ? "probe.claimUsed" : "probe.claimUnused"
        } catch {
          claimStatusKey = "probe.claimUnavailable"
        }
      }
    }

    private func refreshCaptures() {
      guard !busy else { return }
      busy = true
      Task {
        defer { busy = false }
        do {
          let base = try captureBase()
          let records = try await ProbeNotificationLog.shared.readAll(in: base)
          captureCount = records.count
          captureUnavailable = false
        } catch {
          captureUnavailable = true
        }
      }
    }

    private func deleteCaptures() {
      guard !busy else { return }
      busy = true
      Task {
        defer { busy = false }
        do {
          let base = try captureBase()
          try await ProbeNotificationLog.shared.deleteAll(in: base)
          captureCount = 0
          captureUnavailable = false
        } catch {
          captureUnavailable = true
        }
      }
    }

    private func captureBase() throws -> URL {
      try FileManager.default.url(
        for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
    }

    private func refresh() {
      guard !busy, let store else { return }
      busy = true
      Task {
        defer { busy = false }
        await refreshSnapshot(store)
      }
    }

    private func refreshSnapshot(_ store: ProbeProtectedStore) async {
      do {
        snapshot = try await Task.detached(priority: .utility) {
          try ProbeSnapshot.read(from: store)
        }.value
        snapshotUnavailable = false
      } catch {
        // Unknown state must disable scheduling; do not expose underlying errors.
        snapshot = nil
        snapshotUnavailable = true
      }
    }

  }

  #Preview {
    ContentView()
  }
#else
  struct ContentView: View {
    var body: some View { Text("iOS only") }
  }
#endif
