import Foundation
import TallylanePrototype

/// Figures for Overview.
///
/// Only confirmed expenses count, and a month total is withheld while
/// anything that would change it is unknown.
struct OverviewSummary {
  enum Origin: Hashable {
    case sample(String)
    case synced(UUID)
    case recorded(UUID)
  }
  /// Pending is money out that the owner has not yet described.
  enum Status { case expense, pending, other }

  struct Item: Identifiable {
    let id: Origin
    let title: String
    let date: Date
    let minorUnits: Int64
    let currency: String
    /// Nil when the source did not say which way the money went.
    let inflow: Bool?
    let status: Status
  }

  struct Upcoming: Identifiable {
    /// Also the suffix of its localization keys.
    let id: String
    let symbol: String
    /// Nil while the amount for this period is unknown.
    let minorUnits: Int64?
    let confirmed: Bool
  }

  static let timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .gmt

  static let sampleUpcoming: [Upcoming] = [
    .init(id: "tuition", symbol: "graduationcap", minorUnits: 2_000_000, confirmed: true),
    .init(id: "electricity", symbol: "bolt", minorUnits: 350_000, confirmed: false),
    .init(id: "water", symbol: "drop", minorUnits: 150_000, confirmed: false),
    .init(id: "parking", symbol: "car", minorUnits: nil, confirmed: false),
  ]

  let month: Date
  /// Every item, newest first.
  let recent: [Item]
  /// This month's confirmed expenses, newest first.
  let spending: [Item]
  /// Confirmed spending per currency; VND is always present.
  let spent: [(currency: String, minorUnits: Int64)]
  let pendingCount: Int
  /// This month's synced rows whose amount or direction could not be read.
  let unreadableCount: Int
  /// A typed expense and a synced one on the same day for the same amount may be one payment.
  let mayCountTwice: Bool
  let upcoming: [Upcoming]
  /// Nil when nothing is known about upcoming expenses.
  let remainingMinorUnits: Int64?
  let totalMinorUnits: Int64?

  init(
    items: [Item], unreadable: [Date] = [], upcoming: [Upcoming], now: Date, isComplete: Bool
  ) throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = Self.timeZone
    month = calendar.dateInterval(of: .month, for: now)?.start ?? now
    recent = items.sorted { $0.date > $1.date }
    let thisMonth = recent.filter {
      calendar.isDate($0.date, equalTo: now, toGranularity: .month)
    }
    spending = thisMonth.filter { $0.status == .expense }
    pendingCount = thisMonth.count { $0.status == .pending }
    unreadableCount = unreadable.count {
      calendar.isDate($0, equalTo: now, toGranularity: .month)
    }

    var totals = try Spending.total(
      spending.map { item in
        Spending.Entry(
          amount: try Money(minorUnits: item.minorUnits, currencyCode: item.currency),
          direction: .outflow, meaning: .expense, amountConfirmed: true,
          directionConfirmed: true, meaningConfirmed: true)
      })
    let dong = totals.removeValue(forKey: "VND") ?? 0
    spent =
      [("VND", dong)]
      + totals.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }

    let synced = spending.filter { if case .synced = $0.id { true } else { false } }
    mayCountTwice = spending.contains { typed in
      guard case .recorded = typed.id else { return false }
      return synced.contains {
        $0.minorUnits == typed.minorUnits && $0.currency == typed.currency
          && calendar.isDate($0.date, inSameDayAs: typed.date)
      }
    }

    self.upcoming = upcoming
    var remaining: Int64 = 0
    for amount in upcoming.compactMap(\.minorUnits) {
      let (sum, overflow) = remaining.addingReportingOverflow(amount)
      guard !overflow else { throw Spending.CalculationError.overflow }
      remaining = sum
    }
    remainingMinorUnits = upcoming.isEmpty ? nil : remaining
    let (total, overflow) = dong.addingReportingOverflow(remaining)
    guard !overflow else { throw Spending.CalculationError.overflow }
    let known =
      isComplete && !upcoming.isEmpty && upcoming.allSatisfy { $0.minorUnits != nil }
      && pendingCount == 0 && unreadableCount == 0 && !mayCountTwice && spent.count == 1
    totalMinorUnits = known ? total : nil
  }
}

extension OverviewSummary {
  /// The month samples are shown for.
  ///
  /// Samples keep fixed dates, so an entry typed after them moves the summary to its month.
  static func sampleNow(samples: [Date], typed: [Date], now: Date) -> Date {
    (samples + typed.filter { $0 <= now }).max() ?? now
  }
}

extension OverviewSummary.Item {
  init(sample source: PrototypeSource, title: String) {
    self.init(
      id: .sample(source.id), title: title, date: source.date, minorUnits: source.amountVND,
      currency: "VND", inflow: false, status: .expense)
  }

  init?(synced transaction: SepayTransaction) {
    guard let amount = transaction.amountMinorUnitsValue else { return nil }
    let inflow = transaction.direction.map { $0 == .incoming }
    let status: OverviewSummary.Status =
      switch transaction.decision {
      case .expense: .expense
      case nil: inflow != true && transaction.needsReview ? .pending : .other
      default: .other
      }
    self.init(
      id: .synced(transaction.id), title: transaction.displayTitle,
      date: transaction.occurredDate, minorUnits: amount,
      currency: transaction.currency ?? "VND", inflow: inflow, status: status)
  }

  #if DEBUG
    init(recorded record: SyntheticManualEntry.Record, locale: Locale) {
      let value = record.value
      let expense =
        value.direction == .outflow && value.meaning == .expense && value.amountConfirmed
        && value.directionConfirmed && value.meaningConfirmed
      self.init(
        id: .recorded(record.id), title: record.displayTitle(locale: locale),
        date: record.draft.date,
        minorUnits: value.minorUnits, currency: value.currencyCode,
        inflow: value.direction == .inflow, status: expense ? .expense : .other)
    }
  #endif
}
