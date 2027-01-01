#if DEBUG
  import SwiftUI

  /// In-memory household example for the Vietnamese landing-page capture.
  struct SyntheticForecastLandingView: View {
    @ScaledMetric(relativeTo: .largeTitle) private var amountSize = 48.0
    private let expenses = Expense.sample

    var body: some View {
      NavigationStack {
        ScrollView {
          VStack(alignment: .leading, spacing: 20) {
            summary
            VStack(alignment: .leading, spacing: 0) {
              Text("forecast.landing.upcoming")
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 6)
              ForEach(expenses) { expense in
                Divider()
                expenseRow(expense)
              }
            }
            VStack(alignment: .leading, spacing: 6) {
              Label("forecast.landing.suggestion", systemImage: "sparkle")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PrototypeTheme.success)
              Text("forecast.landing.suggestion.body")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            .padding(Metrics.margin)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PrototypeTheme.raised, in: .rect(cornerRadius: Metrics.radiusCard))
            DisclosureGroup("forecast.landing.sources") {
              VStack(alignment: .leading, spacing: 12) {
                ForEach(expenses) { expense in
                  VStack(alignment: .leading, spacing: 2) {
                    Text(expense.label).font(.subheadline.weight(.semibold))
                    Text(expense.evidence).font(.subheadline).foregroundStyle(.secondary)
                  }
                }
              }
              .frame(maxWidth: .infinity, alignment: .leading)
              .padding(.top, 8)
            }
          }
          .frame(maxWidth: 480, alignment: .leading)
          .padding(.horizontal, Metrics.margin)
          .padding(.vertical, 12)
          .frame(maxWidth: .infinity)
        }
        .background(PrototypeTheme.canvas)
        .navigationTitle("forecast.landing.title")
        .navigationBarTitleDisplayMode(.inline)
      }
    }

    private var summary: some View {
      VStack(alignment: .leading, spacing: 8) {
        Label("forecast.landing.period", systemImage: "calendar")
          .font(.subheadline)
        Text("forecast.landing.reserve")
          .font(.headline)
          .padding(.top, 8)
        if let forecast = try? calculate(), let remaining = forecast["VND"] {
          amount(remaining.knownRemainingMinorUnits)
            .font(.system(size: amountSize, weight: .semibold))
            .foregroundStyle(PrototypeTheme.success)
            .accessibilityIdentifier("forecast.landing.amount")
        } else {
          Text("forecast.unavailable").font(.headline)
        }
        Text("forecast.landing.partial")
          .font(.footnote)
          .foregroundStyle(.secondary)
      }
      .padding(Metrics.margin)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: Metrics.radiusCard))
    }

    private func expenseRow(_ expense: Expense) -> some View {
      LabeledContent {
        if let minorUnits = expense.minorUnits {
          amount(minorUnits)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.primary)
        }
      } label: {
        Label {
          VStack(alignment: .leading, spacing: 3) {
            Text(expense.label).font(.subheadline.weight(.medium))
            Text(expense.status).font(.caption).foregroundStyle(.secondary)
          }
        } icon: {
          PrototypeGlyph(symbol: expense.symbol)
            .frame(width: 17, height: 17)
            .foregroundStyle(PrototypeTheme.success)
            .frame(width: 32, height: 32)
            .background(PrototypeTheme.raised, in: .rect(cornerRadius: Metrics.radiusTile))
        }
      }
      .padding(.vertical, 9)
    }

    private func amount(_ minorUnits: Int64) -> Text {
      Text(minorUnits, format: .currency(code: "VND").precision(.fractionLength(0)))
        .monospacedDigit()
    }

    private func calculate() throws -> [String: SyntheticForecast.CurrencyResult] {
      var states: [SyntheticForecast.Source: SyntheticForecast.SourceState] = [:]
      let remaining: [SyntheticForecast.Remaining] = try expenses.map { expense in
        let occurrence = UUID()
        guard let minorUnits = expense.minorUnits else {
          return .init(
            occurrence: occurrence, currencyCode: "VND", candidates: [], selectedCandidate: nil)
        }
        let evidence = SyntheticForecast.Source(id: UUID(), version: 1)
        states[evidence] = .current
        let candidate = SyntheticForecast.Candidate(
          id: UUID(), amount: try Money(minorUnits: minorUnits, currencyCode: "VND"),
          sources: [evidence], assumptions: [])
        return .init(
          occurrence: occurrence, currencyCode: "VND", candidates: [candidate],
          selectedCandidate: candidate.id)
      }
      return try SyntheticForecast.calculate(
        actual: [], remaining: remaining, coverageComplete: true, sourceStates: states)
    }

    private struct Expense: Identifiable {
      let id: String
      let symbol: String
      let minorUnits: Int64?
      let status: LocalizedStringKey

      var label: LocalizedStringKey { LocalizedStringKey("forecast.landing." + id) }
      var evidence: LocalizedStringKey { LocalizedStringKey("forecast.landing." + id + ".source") }

      static let sample: [Self] = [
        .init(id: "rent", symbol: "house", minorUnits: 6_000_000, status: "forecast.landing.known"),
        .init(
          id: "tuition", symbol: "graduationcap", minorUnits: 2_000_000,
          status: "forecast.landing.known"),
        .init(
          id: "electricity", symbol: "bolt", minorUnits: 350_000,
          status: "forecast.landing.estimated"),
        .init(
          id: "water", symbol: "drop", minorUnits: 150_000, status: "forecast.landing.estimated"),
        .init(id: "parking", symbol: "car", minorUnits: nil, status: "forecast.landing.missing"),
      ]
    }
  }
#endif
