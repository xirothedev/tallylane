import Foundation

/// Synthetic-only planning.
///
/// This module does not match real sources or write to a ledger.
enum DuplicateReview {
  enum ValidationError: Error, Equatable {
    case invalidIdentifier, invalidVersion, repeatedCandidate, invalidChoice, notManual
  }
  enum Origin { case automatic, manual }
  enum Destination { case inbox, manualReview }

  struct Namespace: Hashable {
    private let bytes: [UInt8]
    init(_ value: String) throws { bytes = try DuplicateReview.checkedIdentifier(value) }
    #if DEBUG
      var syntheticBytes: [UInt8] { bytes }
    #endif
  }
  struct EventID: Hashable {
    private let bytes: [UInt8]
    init(_ value: String) throws { bytes = try DuplicateReview.checkedIdentifier(value) }
    #if DEBUG
      var syntheticBytes: [UInt8] { bytes }
    #endif
  }
  struct Identity: Hashable {
    let namespace: Namespace
    let eventID: EventID
  }
  enum Evidence {
    case supplied(Identity)
    // Test-only assertion, not a verifier or an authorized real-source contract.
    #if DEBUG
      case syntheticStable(Identity)
    #endif

    var identity: Identity {
      switch self {
      case .supplied(let id): id
      #if DEBUG
        case .syntheticStable(let id): id
      #endif
      }
    }
  }
  struct Event {
    let origin: Origin
    let evidence: Evidence?
    let interpretation: LedgerValue
  }
  struct ObservedEvent {
    let evidence: Evidence
    let interpretation: LedgerValue
    let transactionID: UUID
  }
  struct Candidate {
    let id: UUID
    let version: Int64
    let value: LedgerValue

    init(id: UUID, version: Int64, value: LedgerValue) throws {
      guard version > 0 else { throw ValidationError.invalidVersion }
      self.id = id
      self.version = version
      self.value = value
    }
  }

  enum IdentityConcern { case unverified, conflictingInterpretation, multipleObservations }
  enum Assessment {
    case noKnownMatches
    #if DEBUG
      case syntheticReplay(transactionID: UUID)
    #endif
    case identityReview(destination: Destination, transactionIDs: [UUID], concern: IdentityConcern)
    case review(Review)
  }
  enum ManualChoice {
    case overwrite(UUID)
    case addSeparately
    case cancel
  }
  enum Warning { case possibleDoubleCounting }
  struct Preview {
    let transactionID: UUID
    let expectedVersion: Int64
    let before: LedgerValue
    let after: LedgerValue
    let incoming: Event
    let priorEvents: [ObservedEvent]
  }
  enum Plan {
    case overwrite(Preview)
    case addSeparately(incoming: Event, possibleMatches: [UUID], warning: Warning)
    case cancelled
  }
  struct Review {
    let destination: Destination
    fileprivate let incoming: Event
    fileprivate let candidates: [Candidate]
    fileprivate let observedEvents: [ObservedEvent]

    var candidateIDs: [UUID] { candidates.map(\.id) }

    /// A plan only: a future adapter must atomically revalidate and commit it.
    func plan(_ choice: ManualChoice) throws -> Plan {
      guard destination == .manualReview else { throw ValidationError.notManual }
      switch choice {
      case .cancel: return .cancelled
      case .addSeparately:
        return .addSeparately(
          incoming: incoming, possibleMatches: candidateIDs,
          warning: .possibleDoubleCounting)
      case .overwrite(let id):
        guard let candidate = candidates.first(where: { $0.id == id }) else {
          throw ValidationError.invalidChoice
        }
        return .overwrite(
          Preview(
            transactionID: id, expectedVersion: candidate.version,
            before: candidate.value, after: incoming.interpretation,
            incoming: incoming,
            priorEvents: observedEvents.filter { $0.transactionID == id }))
      }
    }
  }

  static func assess(_ incoming: Event, observed: [ObservedEvent], candidates: [Candidate]) throws
    -> Assessment
  {
    guard Set(candidates.map(\.id)).count == candidates.count else {
      throw ValidationError.repeatedCandidate
    }
    let destination: Destination = incoming.origin == .automatic ? .inbox : .manualReview
    if let evidence = incoming.evidence {
      let matches = observed.filter { $0.evidence.identity == evidence.identity }
      if matches.count > 1 {
        return .identityReview(
          destination: destination, transactionIDs: matches.map(\.transactionID),
          concern: .multipleObservations)
      }
      if let previous = matches.first {
        #if DEBUG
          if case .syntheticStable = evidence, case .syntheticStable = previous.evidence {
            guard previous.interpretation == incoming.interpretation else {
              return .identityReview(
                destination: destination, transactionIDs: [previous.transactionID],
                concern: .conflictingInterpretation)
            }
            return .syntheticReplay(transactionID: previous.transactionID)
          }
        #endif
        return .identityReview(
          destination: destination, transactionIDs: [previous.transactionID], concern: .unverified)
      }
    }
    guard !candidates.isEmpty else { return .noKnownMatches }
    return .review(
      Review(
        destination: destination, incoming: incoming, candidates: candidates,
        observedEvents: observed))
  }

  private static func checkedIdentifier(_ value: String) throws -> [UInt8] {
    let bytes = Array(value.utf8)
    guard (1...256).contains(bytes.count),
      !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      !value.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
    else {
      throw ValidationError.invalidIdentifier
    }
    return bytes
  }
}
