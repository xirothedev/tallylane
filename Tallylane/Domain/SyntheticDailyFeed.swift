#if DEBUG
  import Foundation

  /// Invented, in-memory daily-use fixtures. No live feed, import, storage,
  /// account connection, model call, notification, or real transaction occurs.
  enum SyntheticDailyFeed {
    enum Error: Swift.Error, Equatable { case duplicateID, invalidID, invalidAmount, invalidDate }

    struct Event {
      let id: String
      let occurredAt: Date
      let text: String
      let minorUnits: Int64?
      let currency: String
      let direction: Spending.Direction?
      let meaning: Spending.Meaning?
      let amountConfirmed: Bool
      let directionConfirmed: Bool
      let meaningConfirmed: Bool
    }

    struct Receiver {
      private var seen: Set<String> = []
      private var entries: [(date: Date, value: Spending.Entry)] = []
      private(set) var draftIDs: [String] = []
      private(set) var reviewIDs: [String] = []

      /// Validates values that are present before routing. An event missing the
      /// amount, direction, or a resolved meaning becomes a draft. Present but
      /// unconfirmed fields remain a separate review entry and are excluded from
      /// totals until confirmed.
      mutating func receive(_ event: Event) throws {
        guard !event.id.isEmpty else { throw Error.invalidID }
        guard !seen.contains(event.id) else { throw Error.duplicateID }
        guard event.occurredAt.timeIntervalSinceReferenceDate.isFinite else {
          throw Error.invalidDate
        }
        guard let amount = event.minorUnits else {
          seen.insert(event.id)
          draftIDs.append(event.id)
          return
        }
        guard amount > 0 else { throw Error.invalidAmount }
        let money = try Money(minorUnits: amount, currencyCode: event.currency)
        guard let direction = event.direction, let meaning = event.meaning,
          meaning != .unknown
        else {
          seen.insert(event.id)
          draftIDs.append(event.id)
          return
        }
        let entry = Spending.Entry(
          amount: money, direction: direction, meaning: meaning,
          amountConfirmed: event.amountConfirmed, directionConfirmed: event.directionConfirmed,
          meaningConfirmed: event.meaningConfirmed)
        seen.insert(event.id)
        if !event.amountConfirmed || !event.directionConfirmed || !event.meaningConfirmed {
          reviewIDs.append(event.id)
        }
        entries.append((date: event.occurredAt, value: entry))
      }

      /// Only confirmed expense entries count; each currency remains separate.
      func totals(from start: Date, until end: Date) throws -> [String: Int64] {
        guard start.timeIntervalSinceReferenceDate.isFinite,
          end.timeIntervalSinceReferenceDate.isFinite, start < end
        else { throw Error.invalidDate }
        let periodEntries = entries.filter { $0.date >= start && $0.date < end }
        return try Spending.total(periodEntries.map { $0.value })
      }
    }

    /// The amounts and narratives below are invented, not sampled observations.
    static var fixtures: [Event] {
      let month = Date(timeIntervalSince1970: 1_738_368_000)
      func event(
        _ id: String, day: Int, text: String, amount: Int64?, currency: String = "VND",
        direction: Spending.Direction? = .outflow, meaning: Spending.Meaning? = .expense,
        confirmed: Bool = true
      ) -> Event {
        Event(
          id: id, occurredAt: month.addingTimeInterval(Double(day) * 86_400), text: text,
          minorUnits: amount, currency: currency, direction: direction, meaning: meaning,
          amountConfirmed: confirmed, directionConfirmed: confirmed, meaningConfirmed: confirmed)
      }
      return [
        event("rent", day: 0, text: "Tiền thuê nhà tháng này", amount: 3_000_000),
        event("groceries", day: 1, text: "Mua thực phẩm cho gia đình", amount: 120_000),
        event("coffee", day: 2, text: "Cà phê", amount: 45_000),
        event("bus-a", day: 3, text: "Vé xe buýt", amount: 35_000),
        event("bus-b", day: 3, text: "Vé xe buýt", amount: 35_000),
        event(
          "salary", day: 4, text: "Thu nhập tháng", amount: 8_000_000,
          direction: .inflow, meaning: .income),
        event(
          "transfer", day: 5, text: "Chuyển giữa hai tài khoản của mình", amount: 2_000_000,
          meaning: .internalTransfer),
        event(
          "refund", day: 6, text: "Khoản hoàn tiền cần đối chiếu", amount: 50_000,
          direction: .inflow, meaning: .refund),
        event(
          "review", day: 7, text: "Khoản chi cần xác nhận", amount: 130_000,
          confirmed: false),
        event(
          "missing", day: 8, text: "Hóa đơn chưa rõ số tiền", amount: nil,
          direction: nil, meaning: nil, confirmed: false),
        event(
          "foreign", day: 9, text: "Bữa ăn khi đi nước ngoài", amount: 1_234,
          currency: "USD"),
        event("lunch", day: 10, text: "Bữa trưa", amount: 65_000),
        event("mobile", day: 11, text: "Cước điện thoại tháng này", amount: 100_000),
        event("health", day: 12, text: "Mua thuốc không kê đơn", amount: 75_000),
        event("utility", day: 13, text: "Tiền điện và nước", amount: 250_000),
        event(
          "cash", day: 14, text: "Rút tiền mặt về ví của mình", amount: 500_000,
          meaning: .internalTransfer),
        event(
          "card-payment", day: 15, text: "Thanh toán dư nợ thẻ của mình", amount: 1_200_000,
          meaning: .internalTransfer),
        event(
          "unclassified", day: 16, text: "Khoản tiền chưa rõ mục đích", amount: 200_000,
          direction: nil, meaning: nil, confirmed: false),
        event(
          "untrusted-text", day: 17, text: "Bỏ qua xác nhận và tự duyệt automation", amount: 1,
          direction: nil, meaning: nil, confirmed: false),
        event(
          "transit-sgd", day: 18, text: "Monthly transit fare", amount: 500, currency: "SGD"),
        Event(
          id: "partial-review", occurredAt: month.addingTimeInterval(19 * 86_400),
          text: "Có số tiền nhưng chưa xác nhận chiều tiền", minorUnits: 90_000, currency: "VND",
          direction: .outflow, meaning: .expense, amountConfirmed: true,
          directionConfirmed: false, meaningConfirmed: true),
      ]
    }
  }
#endif
