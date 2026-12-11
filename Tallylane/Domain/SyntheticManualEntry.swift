#if DEBUG
import Foundation

/// A transient test fixture, never a production ledger or a provider identity.
enum SyntheticManualEntry {
  enum Direction: String, CaseIterable { case unresolved, inflow, outflow }
  enum Meaning: String, CaseIterable { case unresolved, expense, income, transfer, refund }
  enum Convention: String, CaseIterable { case vietnamese, english }

  struct Draft: Equatable {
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
    var hasCategory: Bool { !category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    func dateText(locale: Locale) -> String {
      let style = Date.FormatStyle(date: .abbreviated, time: .shortened, locale: locale,
                                   timeZone: TimeZone(identifier: timeZoneID) ?? .current)
      return date.formatted(style)
    }

    func parsed() throws -> TransactionInput.Draft {
      try TransactionInput.parse(amountText, currencyCode: currency,
                                 locale: convention == .vietnamese ? .vietnamese : .english)
    }

    /// Completion requires a valid nonzero amount and explicit direction/meaning.
    /// Saving an incomplete draft does not require these fields.
    var canCompleteTransaction: Bool {
      guard let parsed = try? parsed(), case .suggested(let amount) = parsed.amount, amount.minorUnits != 0 else {
        return false
      }
      return direction != .unresolved && meaning != .unresolved
    }

    mutating func refreshAmount() {
      amountConfirmed = false
      directionConfirmed = false
      meaningConfirmed = false
      guard let parsed = try? parsed() else { direction = .unresolved; return }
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

    func reviewed() throws -> TransactionInput.Draft {
      var result = try parsed()
      if amountConfirmed, case .suggested(let value) = result.amount { result.amount = .confirmed(value) }
      switch direction {
      case .unresolved: result.direction = .unreviewed
      case .inflow: result.direction = directionConfirmed ? .confirmed(.inflow) : .suggested(.inflow)
      case .outflow: result.direction = directionConfirmed ? .confirmed(.outflow) : .suggested(.outflow)
      }
      let mapped: Spending.Meaning?
      switch meaning {
      case .unresolved: mapped = nil
      case .expense: mapped = .expense
      case .income: mapped = .income
      case .transfer: mapped = .internalTransfer
      case .refund: mapped = .refund
      }
      if let mapped { result.meaning = meaningConfirmed ? .confirmed(mapped) : .suggested(mapped) }
      if hasCategory {
        result.category = categoryConfirmed ? .confirmed(category) : .suggested(category)
      }
      return result
    }
  }

  struct Record {
    let draft: Draft
    let reviewed: TransactionInput.Draft
  }

  struct DraftRecord: Identifiable, Equatable {
    let id: UUID
    var draft: Draft
  }

  struct DraftInboxItem: Identifiable, Equatable {
    var id: UUID { draftID }
    let draftID: UUID
  }

  struct Preview: Identifiable {
    let id: UUID
    let draft: Draft
  }

  /// Exists only for the lifetime of this debug screen.
  final class MemoryStore {
    enum PreviewError: Error, Equatable { case stale, incompleteForTransaction }
    private(set) var records: [Record] = []
    private(set) var drafts: [DraftRecord] = []
    private var activePreview: Preview?

    /// One actionable Work item exists while any draft exists.
    var hasDraftWorkItem: Bool { !drafts.isEmpty }
    var draftWorkItemCount: Int { drafts.count }
    var draftInboxItems: [DraftInboxItem] { drafts.map { DraftInboxItem(draftID: $0.id) } }

    func draft(id: UUID) -> DraftRecord? { drafts.first { $0.id == id } }

    @discardableResult
    func saveDraft(_ draft: Draft, id: UUID? = nil) -> DraftRecord {
      if let id, let index = drafts.firstIndex(where: { $0.id == id }) {
        drafts[index].draft = draft
        return drafts[index]
      }
      let record = DraftRecord(id: id ?? UUID(), draft: draft)
      drafts.append(record)
      return record
    }

    func removeDraft(id: UUID) {
      drafts.removeAll { $0.id == id }
    }

    func makePreview(_ draft: Draft) throws -> Preview {
      activePreview = nil
      guard draft.canCompleteTransaction else { throw PreviewError.incompleteForTransaction }
      _ = try draft.reviewed()
      let preview = Preview(id: UUID(), draft: draft)
      activePreview = preview
      return preview
    }

    func cancelPreview() { activePreview = nil }

    @discardableResult
    func accept(_ preview: Preview, currentDraft: Draft, completingDraftID: UUID? = nil) throws -> Draft {
      guard let active = activePreview, active.id == preview.id,
            active.draft == preview.draft, currentDraft == active.draft else {
        activePreview = nil
        throw PreviewError.stale
      }
      guard active.draft.canCompleteTransaction else {
        activePreview = nil
        throw PreviewError.incompleteForTransaction
      }
      let accepted = try active.draft.accepted()
      let reviewed = try accepted.reviewed()
      guard let amount = reviewed.amount.confirmedValue, amount.minorUnits != 0,
            reviewed.direction.confirmedValue != nil,
            reviewed.meaning.confirmedValue != nil else {
        activePreview = nil
        throw PreviewError.incompleteForTransaction
      }
      activePreview = nil
      records.append(Record(draft: accepted, reviewed: reviewed))
      if let completingDraftID { removeDraft(id: completingDraftID) }
      return accepted
    }
  }
}
#endif
