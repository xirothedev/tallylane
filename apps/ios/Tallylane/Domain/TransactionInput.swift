/// Parsed values remain subject to independent field review.
enum TransactionInput {
  enum Sign {
    case plus
    case minus
    case unsigned
  }
  enum Field<Value> {
    case unreviewed
    case suggested(Value)
    case confirmed(Value)

    var confirmedValue: Value? {
      guard case .confirmed(let value) = self else { return nil }
      return value
    }
  }

  struct Draft {
    let sign: Sign
    var amount: Field<Money>
    var direction: Field<Spending.Direction>
    var meaning: Field<Spending.Meaning>
    var category: Field<String>

    /// Returns nil while an essential field needs review; the caller must surface that state.
    func spendingEntry() -> Spending.Entry? {
      guard let amount = amount.confirmedValue,
        let direction = direction.confirmedValue,
        let meaning = meaning.confirmedValue, meaning != .unknown
      else { return nil }
      return Spending.Entry(
        amount: amount, direction: direction, meaning: meaning,
        amountConfirmed: true, directionConfirmed: true,
        meaningConfirmed: true, category: category.confirmedValue)
    }
  }

  static func parse(_ input: String, currencyCode: String, locale: AmountInput.Locale) throws
    -> Draft
  {
    let sign: Sign
    let direction: Field<Spending.Direction>
    let magnitude: String
    switch input.first {
    case "+":
      sign = .plus
      direction = .suggested(.inflow)
      magnitude = String(input.dropFirst())
    case "-":
      sign = .minus
      direction = .suggested(.outflow)
      magnitude = String(input.dropFirst())
    default:
      sign = .unsigned
      direction = .unreviewed
      magnitude = input
    }
    let amount = try AmountInput.parse(magnitude, currencyCode: currencyCode, locale: locale)
    return Draft(
      sign: sign, amount: .suggested(amount), direction: direction,
      meaning: .unreviewed, category: .unreviewed)
  }
}
