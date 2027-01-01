import Foundation

enum AmountInputConvention: String, CaseIterable, Codable {
  case vietnamese, english

  static let preferenceKey = "accessibility.amountInputConvention"
  static var preferred: Self {
    UserDefaults.standard.string(forKey: preferenceKey).flatMap(Self.init(rawValue:))
      ?? .vietnamese
  }
}

/// A transaction typed by the user, and its review before it is recorded.
enum ManualEntry {
  enum Direction: String, CaseIterable, Codable { case unresolved, inflow, outflow }
  enum Meaning: String, CaseIterable, Codable {
    case unresolved, expense, income, transfer, refund
  }
  typealias Convention = AmountInputConvention

  struct Draft: Equatable, Codable {
    var amountText = ""
    var currency = "VND"
    var convention: Convention = .vietnamese
    var direction: Direction = .unresolved
    var meaning: Meaning = .unresolved
    var amountConfirmed = false
    var directionConfirmed = false
    var meaningConfirmed = false
    var category = ""
    var categoryConfirmed = false
    var note = ""
    var account = ""
    var source = ""
    var date = Date()
    var timeZoneID = TimeZone.current.identifier
    var photoFingerprints: [String]?
    var hasCategory: Bool { !category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    mutating func suggestPhotoFields(
      _ photo: AgentPhotoReview.Details, source: String, includeDate: Bool
    ) {
      if self.source.isEmpty { self.source = source }
      if note.isEmpty, let description = photo.description { note = description }
      if includeDate, let date = photo.date {
        self.date = date
        timeZoneID = "Asia/Ho_Chi_Minh"
      }
      if case .suggestion(let amount, let inflow) = photo.review,
        amountText.isEmpty, currency == "VND"
      {
        amountText = String(amount)
        if direction == .unresolved, let inflow { direction = inflow ? .inflow : .outflow }
      }
    }

    mutating func retainPhotoFingerprints(_ fingerprints: [String]) {
      guard !fingerprints.isEmpty else { return }
      photoFingerprints = Set((photoFingerprints ?? []) + fingerprints).sorted()
    }

    func dateText(locale: Locale) -> String {
      let style = Date.FormatStyle(
        date: .abbreviated, time: .shortened, locale: locale,
        timeZone: TimeZone(identifier: timeZoneID) ?? .current)
      return date.formatted(style)
    }

    func parsed() throws -> TransactionInput.Draft {
      try TransactionInput.parse(
        amountText, currencyCode: currency,
        locale: convention == .vietnamese ? .vietnamese : .english)
    }

    /// Completion uses the same confirmed-field rule as preview acceptance.
    ///
    /// Accepting the preview confirms the suggested values it presents, so a known but
    /// unconfirmed direction or meaning is completable. Saving an incomplete draft does not
    /// require these fields.
    var canCompleteTransaction: Bool {
      guard let accepted = try? accepted(), let reviewed = try? accepted.reviewed(),
        let amount = reviewed.amount.confirmedValue, amount.minorUnits != 0
      else {
        return false
      }
      return reviewed.direction.confirmedValue != nil
        && reviewed.meaning.confirmedValue != nil
    }

    mutating func refreshAmount() {
      amountConfirmed = false
      directionConfirmed = false
      meaningConfirmed = false
      guard let parsed = try? parsed() else {
        direction = .unresolved
        return
      }
      switch parsed.sign {
      case .plus: direction = .inflow
      case .minus: direction = .outflow
      case .unsigned: direction = .unresolved
      }
    }

    /// Only an explicit menu choice confirms this field, including a suggested value.
    mutating func selectDirection(_ value: Direction) {
      direction = value
      directionConfirmed = value != .unresolved
    }

    mutating func selectMeaning(_ value: Meaning) {
      meaning = value
      meaningConfirmed = value != .unresolved
    }

    /// Accepting a preview confirms its concrete values, never unknowns.
    func accepted() throws -> Draft {
      _ = try parsed()
      var result = self
      result.amountConfirmed = true
      result.directionConfirmed = direction != .unresolved
      result.meaningConfirmed = meaning != .unresolved
      result.categoryConfirmed = hasCategory
      return result
    }

    func ledgerValue() throws -> LedgerValue {
      let parsed = try parsed()
      guard case .suggested(let amount) = parsed.amount else {
        throw AmountInput.ValidationError.malformed
      }
      let dir: LedgerValue.Direction
      switch direction {
      case .inflow: dir = .inflow
      case .outflow: dir = .outflow
      case .unresolved: throw AmountInput.ValidationError.malformed
      }
      let mean: LedgerValue.Meaning
      switch meaning {
      case .expense: mean = .expense
      case .income: mean = .income
      case .transfer: mean = .internalTransfer
      case .refund: mean = .refund
      case .unresolved: mean = .unknown
      }
      let trimmedCategory = category.trimmingCharacters(in: .whitespacesAndNewlines)
      let trimmedAccount = account.trimmingCharacters(in: .whitespacesAndNewlines)
      let trimmedSource = source.trimmingCharacters(in: .whitespacesAndNewlines)
      return LedgerValue(
        minorUnits: amount.minorUnits,
        currencyCode: amount.currencyCode,
        direction: dir,
        meaning: mean,
        amountConfirmed: amountConfirmed,
        directionConfirmed: directionConfirmed,
        meaningConfirmed: meaningConfirmed,
        category: trimmedCategory.isEmpty ? nil : trimmedCategory,
        categoryConfirmed: categoryConfirmed && !trimmedCategory.isEmpty,
        accountID: trimmedAccount.isEmpty ? nil : trimmedAccount,
        accountConfirmed: !trimmedAccount.isEmpty,
        sourceID: trimmedSource.isEmpty ? nil : trimmedSource,
        sourceConfirmed: !trimmedSource.isEmpty,
        occurredAt: date)
    }

    func reviewed() throws -> TransactionInput.Draft {
      var result = try parsed()
      if amountConfirmed, case .suggested(let value) = result.amount {
        result.amount = .confirmed(value)
      }
      result.direction = reviewedDirection()
      if let mapped = reviewedMeaning() {
        result.meaning = meaningConfirmed ? .confirmed(mapped) : .suggested(mapped)
      }
      if hasCategory {
        result.category = categoryConfirmed ? .confirmed(category) : .suggested(category)
      }
      return result
    }

    private func reviewedDirection() -> TransactionInput.Field<Spending.Direction> {
      switch direction {
      case .unresolved: return .unreviewed
      case .inflow:
        if directionConfirmed { return .confirmed(.inflow) }
        return .suggested(.inflow)
      case .outflow:
        if directionConfirmed { return .confirmed(.outflow) }
        return .suggested(.outflow)
      }
    }

    private func reviewedMeaning() -> Spending.Meaning? {
      switch meaning {
      case .unresolved: nil
      case .expense: .expense
      case .income: .income
      case .transfer: .internalTransfer
      case .refund: .refund
      }
    }
  }

  struct Record: Identifiable {
    let id: UUID
    var draft: Draft
    var reviewed: TransactionInput.Draft
    var value: LedgerValue
    var version: Int64
    var revisions: [Revision]
    var possibleDuplicateOf: [UUID] = []
  }

  struct Revision {
    let before: LedgerValue
    let after: LedgerValue
    let beforeDraft: Draft
    let afterDraft: Draft
    let origin: String
    let time: Date
  }

  struct DraftRecord: Identifiable, Equatable, Codable {
    let id: UUID
    var draft: Draft
    /// Changes with every local edit, so an open preview can notice it is out of date.
    var revision = UUID()
    /// The server's revision of this draft; 0 until it is first saved there.
    var serverRevision = 0
  }

  struct Snapshot {
    var drafts: [DraftRecord] = []
    var records: [Record] = []
  }

  enum StorageError: Error, Equatable {
    case unavailable, conflict, photoAlreadyCaptured, full

    /// Localization key explaining why a write failed.
    static func messageKey(_ error: any Error) -> String {
      error as? Self == .full ? "server.error.quotaExceeded" : "transaction.storage.error"
    }
  }

  struct DraftInboxItem: Identifiable, Equatable {
    var id: UUID { draftID }
    let draftID: UUID
  }

  struct Preview: Identifiable {
    let id: UUID
    let draft: Draft
    let completingDraftID: UUID?
    let completingDraftRevision: UUID?
  }

  /// A stale or incomplete overwrite preview.
  enum PreviewError: Error, Equatable { case stale, incompleteForTransaction }
  /// A stale or invalid duplicate candidate.
  enum DuplicateError: Error, Equatable { case stale, invalidCandidate }
  /// One ledger record that may match the draft under review.
  struct DuplicateMatch: Identifiable, Equatable {
    let id: UUID
    let version: Int64
    let value: LedgerValue
    let draft: Draft
    var candidate: DuplicateReview.Candidate {
      get throws { try DuplicateReview.Candidate(id: id, version: version, value: value) }
    }
  }
  /// Duplicate review presented for the current draft.
  struct DuplicateReviewState: Identifiable {
    let id = UUID()
    let draft: Draft
    let completingDraftID: UUID?
    let completingDraftRevision: UUID?
    let review: DuplicateReview.Review
    let matches: [DuplicateMatch]
  }
  /// Before-and-after values for confirming an overwrite.
  struct OverwritePreview: Identifiable {
    let id = UUID()
    let stateID: UUID
    let completingDraftID: UUID?
    let completingDraftRevision: UUID?
    let plan: DuplicateReview.Preview
    let draft: Draft
    let beforeDraft: Draft
    let afterDraft: Draft
  }

}
