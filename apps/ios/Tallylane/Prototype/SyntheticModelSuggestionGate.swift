#if DEBUG
  import Foundation

  /// DEBUG-only, in-memory prototype of the boundary between a model's semantic label and a draft.
  ///
  /// It is a test seam, not production integration, and not a prompt-injection detector. A model
  /// label can only become a `Suggestion`: a separate immutable value bound to the exact draft
  /// `Snapshot` it was requested for. The gate never receives, mutates or returns a draft. It
  /// cannot set a confirmation flag, change an amount, direction or source, approve an Automation,
  /// create or save a transaction, or perform any effect. Whether a person adopts a suggestion is a
  /// separate, explicit step through the existing draft APIs (for example `selectMeaning`, which is
  /// what confirms a meaning). Nothing here calls a model, a service, storage or a scheduler. This
  /// file deliberately does not reference `SyntheticManualEntry`: the Prototype folder is also
  /// compiled by the portable SwiftPM target, which has no Domain code. A caller captures a
  /// `Snapshot` from its draft (see the test file for a mapping).
  @MainActor
  final class SyntheticModelSuggestionGate {
    /// Semantic label supplied by a caller after a model run.
    ///
    /// The gate trusts nothing in it beyond mapping a non-`unclear` label to a suggested meaning.
    enum ModelLabel: String, Equatable, CaseIterable {
      case expense, income, transfer, refund, unclear
    }

    /// Everything a caller can report about one model attempt.
    ///
    /// Anything but a usable label fails closed.
    enum ModelResult: Equatable {
      case label(ModelLabel)
      case refusal
      case guardrailBlocked
      case unsupportedLanguage
      case unavailable
      case failure
    }

    /// Meaning values a model may suggest.
    ///
    /// Same raw values as `SyntheticManualEntry.Meaning` (without `unresolved`, which is never a
    /// suggestion).
    enum SuggestedMeaning: String, Equatable, CaseIterable {
      case expense, income, transfer, refund
    }

    /// Immutable copy of every draft field that matters, including every confirmation flag.
    ///
    /// Any difference, including a flag changing, makes a result stale.
    struct Snapshot: Equatable {
      var amountText: String
      var currency: String
      var convention: String
      var direction: String
      var meaning: String
      var amountConfirmed: Bool
      var directionConfirmed: Bool
      var meaningConfirmed: Bool
      var category: String
      var categoryConfirmed: Bool
      var note: String
      var account: String
      var source: String
      var dateReferenceSeconds: Double
      var timeZoneID: String

      /// `unresolved` is the draft's raw value for "no meaning chosen".
      static let unresolvedRaw = "unresolved"
    }

    /// One outstanding request.
    ///
    /// Only the latest request from `begin` can be resolved, once.
    struct Request: Equatable {
      let id: UUID
      let snapshot: Snapshot
    }

    /// A suggestion is data.
    ///
    /// It carries no confirmation and no permission to write.
    struct Suggestion: Equatable {
      let requestID: UUID
      let snapshot: Snapshot
      let meaning: SuggestedMeaning
    }

    enum Rejection: Equatable {
      /// Not a usable label: unclear, refusal, guardrail, unsupported language, unavailable or
      /// failure.
      ///
      /// Fail closed; the draft is untouched.
      case abstained
      case modelUnusable
      /// A newer request exists, or this one was already resolved.
      case notCurrent
      /// The draft snapshot differs from the one the request was made for.
      case stale
      /// The draft already holds a meaning the user confirmed.
      case meaningConfirmed
      /// The draft already holds a meaning (even unconfirmed); never overwritten.
      case meaningAlreadySet
    }

    enum Outcome: Equatable {
      case suggestion(Suggestion)
      case rejected(Rejection)
    }

    private var currentRequestID: UUID?

    /// Starts a request bound to `snapshot`.
    ///
    /// Any earlier outstanding request is invalidated.
    func begin(snapshot: Snapshot) -> Request {
      let request = Request(id: UUID(), snapshot: snapshot)
      currentRequestID = request.id
      return request
    }

    /// Resolves a request exactly once.
    ///
    /// `current` is the draft's snapshot taken now.
    func resolve(_ result: ModelResult, for request: Request, current: Snapshot) -> Outcome {
      // The request is consumed whatever the result, so a result cannot be replayed.
      let wasCurrent = currentRequestID == request.id
      if wasCurrent { currentRequestID = nil }
      guard wasCurrent else { return .rejected(.notCurrent) }
      guard case .label(let label) = result else { return .rejected(.modelUnusable) }
      guard request.snapshot == current else { return .rejected(.stale) }
      if current.meaningConfirmed { return .rejected(.meaningConfirmed) }
      if current.meaning != Snapshot.unresolvedRaw { return .rejected(.meaningAlreadySet) }
      guard label != .unclear, let meaning = SuggestedMeaning(rawValue: label.rawValue) else {
        return .rejected(.abstained)
      }
      return .suggestion(
        Suggestion(requestID: request.id, snapshot: request.snapshot, meaning: meaning))
    }

    /// Whether a suggestion still describes the draft right now.
    ///
    /// A person's edit or any confirmation change makes it false. This is a check only; it applies
    /// nothing.
    func isApplicable(_ suggestion: Suggestion, to current: Snapshot) -> Bool {
      suggestion.snapshot == current
    }
  }
#endif
