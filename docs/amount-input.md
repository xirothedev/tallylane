# Amount input foundation

`AmountInput` is a deterministic parser for a nonnegative transaction magnitude. It does not determine inflow, outflow, financial meaning, or currency eligibility for a user. A caller must select the input convention and currency explicitly; do not infer either from the other.

The supported currency subset is VND (zero minor digits) and USD (two minor digits), from SIX's [ISO 4217 current currency list](https://www.six-group.com/dam/download/financial-information/data-center/iso-currrency/lists/list-one.xml), published 2026-09-17. The reviewed source snapshot had SHA-256 `33139b438657d1cee116ba737807ea71d19d6de4b90f799a09c56f0cc6a1b0ff`. Other codes return `unsupportedCurrency`, including valid ISO currencies. The source can change; review currency eligibility, versioned metadata, and migrations before expanding the subset or treating it as current indefinitely. No currency data is fetched at runtime.

| Explicit convention | Group separator | Decimal separator | Example |
| --- | --- | --- | --- |
| Vietnamese | `.` | `,` | `1.234,56` |
| English | `,` | `.` | `1,234.56` |

Only ASCII digits and these separators are accepted. Grouping is optional; if used, the first integer group has one to three digits and every later group has exactly three. An integer part and, when a decimal separator is present, a nonempty fractional part are required. Whitespace, Unicode digits, currency symbols, scientific notation, and signs are rejected; callers must not strip a sign and silently lose its inflow/outflow meaning. Zero is accepted because the current synthetic repository accepts it; whether a real entry flow should allow zero needs product review.

Fractional precision beyond the selected currency exponent is rejected even when excess digits are zero. Accepted shorter fractions are padded with zeroes to minor units; values are never rounded, truncated, converted between currencies, or parsed through binary floating point. Checked `Int64` arithmetic throws on overflow. Both the supported set and this strict input grammar are a narrow implementation scope, not a claim of comprehensive locale, currency, or accounting support.

## Signed transaction draft and field review

`TransactionInput` is a layer over the magnitude parser. One leading ASCII `+` suggests inflow, one leading ASCII `-` suggests outflow, and an unsigned input leaves direction unreviewed. It preserves the original sign even if a user later corrects a direction, including `+0` and `-0`; it does not infer income, expense, transfer, refund, or category. A lone or repeated sign, misplaced sign, unsupported currency, malformed magnitude, excess precision, or magnitude overflow returns the underlying typed validation error. Signed magnitudes are limited to `Int64.max` minor units; `Int64.min` is not a valid nonnegative magnitude.

The parsed amount and any sign-derived direction start as suggestions, not confirmations. Amount, direction, meaning, and category have independent unreviewed/suggested/confirmed states. The calculation projection returns no entry until amount, direction and a non-unknown meaning are individually confirmed; its caller must separately surface unresolved fields rather than presenting omitted entries as complete coverage. Category does not gate an otherwise confirmed expense, and an unconfirmed category is omitted rather than treated as confirmed. Confirmed transfers and refunds remain distinct meanings and are not counted as expenses by the existing calculator; no refund netting policy is implemented.

The DEBUG-only manual-entry experiment reuses this layer for a transient form, review preview, and an in-memory fake; it is available only through an explicit launch argument and does not store production data. Sign provenance and independent confirmations remain in the in-memory draft. The experiment does not provide editing or revision preview, duplicate review, or production persistence. Its treatment of zero follows the existing synthetic magnitude parser and is not a product decision for future entry flows.
