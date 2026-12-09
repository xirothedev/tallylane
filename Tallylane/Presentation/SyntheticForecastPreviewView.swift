#if DEBUG
  import SwiftUI

  /// A launch-argument-only fixture, with no persistent or user financial data.
  struct SyntheticForecastPreviewView: View {
    @State private var missingEstimate = true
    @State private var finished = false
    @State private var timeZoneIdentifier = SyntheticForecastPeriod.defaultTimeZoneIdentifier
    @State private var recalculatedChanged: Bool?
    @Environment(\.locale) private var locale

    private static let asOf = Date(timeIntervalSince1970: 1_739_595_600)
    /// A synthetic choice set for this DEBUG preview; the production picker is undecided.
    private static let timeZoneIdentifiers = [
      SyntheticForecastPeriod.defaultTimeZoneIdentifier,
      "UTC",
      "America/Los_Angeles",
      "Pacific/Kiritimati",
    ]

    var body: some View {
      if finished {
        AppShell()
      } else {
        NavigationStack {
          Form {
            Section {
              Label("forecast.synthetic.notice", systemImage: "flask")
                .font(.footnote)
            }
            Section("forecast.period") {
              LabeledContent("forecast.month", value: monthLabel)
              Picker("forecast.timezone", selection: $timeZoneIdentifier) {
                ForEach(Self.timeZoneIdentifiers, id: \.self) { identifier in
                  Text(identifier).tag(identifier)
                }
              }
              .pickerStyle(.navigationLink)
              .accessibilityIdentifier("forecast.timezone")
              .onChange(of: timeZoneIdentifier) { old, new in
                recalculatedChanged = summary(for: old) != summary(for: new)
              }
            }
            if let recalculatedChanged {
              Section("forecast.recalculation") {
                Text("forecast.recalculated")
                  .accessibilityIdentifier("forecast.recalculation.notice")
                Text(
                  recalculatedChanged
                    ? LocalizedStringKey("forecast.recalculated.changed")
                    : LocalizedStringKey("forecast.recalculated.unchanged")
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("forecast.recalculation.detail")
              }
            }
            Section("forecast.summary") {
              if let output = fixture(timeZoneIdentifier: timeZoneIdentifier),
                let vnd = output.currencies["VND"]
              {
                LabeledContent("forecast.actual") {
                  amount(vnd.actualMinorUnits)
                    .accessibilityIdentifier("forecast.actual.value")
                }
                if let total = vnd.totalMinorUnits, !output.needsReview {
                  LabeledContent("forecast.remaining") {
                    amount(vnd.knownRemainingMinorUnits)
                      .accessibilityIdentifier("forecast.remaining.value")
                  }
                  LabeledContent("forecast.total") {
                    amount(total)
                      .accessibilityIdentifier("forecast.total.value")
                  }
                } else {
                  Label("forecast.incomplete", systemImage: "exclamationmark.triangle")
                    .accessibilityIdentifier("forecast.incomplete")
                  Text("forecast.incomplete.detail")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
              } else {
                Label("forecast.unavailable", systemImage: "exclamationmark.triangle")
              }
            }
            Section("forecast.sources") {
              NavigationLink {
                Form {
                  Text("forecast.synthetic.payment.detail")
                  LabeledContent("forecast.actual") { amount(400_000) }
                }
                .navigationTitle("forecast.synthetic.payment")
              } label: {
                Text("forecast.synthetic.payment")
              }
              .accessibilityIdentifier("forecast.source.payment")
              if missingEstimate {
                Label("forecast.synthetic.estimate.missing", systemImage: "questionmark.circle")
                  .accessibilityIdentifier("forecast.source.missing")
              } else {
                NavigationLink {
                  Form {
                    Text("forecast.synthetic.estimate.detail")
                    LabeledContent("forecast.synthetic.estimate") { amount(1_000_000) }
                  }
                  .navigationTitle("forecast.synthetic.estimate")
                } label: {
                  Text("forecast.synthetic.estimate")
                }
                .accessibilityIdentifier("forecast.source.estimate")
              }
            }
            Section {
              Button {
                missingEstimate.toggle()
                recalculatedChanged = nil
              } label: {
                Text(
                  LocalizedStringKey(
                    missingEstimate
                      ? "forecast.synthetic.useEstimate" : "forecast.synthetic.removeEstimate"))
              }
              .accessibilityIdentifier("forecast.synthetic.toggle")
            }
          }
          .navigationTitle("forecast.synthetic.title")
          .navigationBarTitleDisplayMode(.inline)
          .toolbar {
            ToolbarItem(placement: .cancellationAction) {
              Button("action.close") { finished = true }
                .accessibilityIdentifier("forecast.synthetic.close")
            }
          }
        }
      }
    }

    private func amount(_ value: Int64) -> some View {
      Text(value, format: .currency(code: "VND").precision(.fractionLength(0)))
        .monospacedDigit()
    }

    private var monthLabel: String { monthLabel(for: timeZoneIdentifier) }

    private func monthLabel(for timeZoneIdentifier: String) -> String {
      guard
        let period = try? SyntheticForecastPeriod.current(
          asOf: Self.asOf, timeZoneIdentifier: timeZoneIdentifier),
        let timeZone = TimeZone(identifier: period.timeZoneIdentifier)
      else { return "?" }
      let formatter = DateFormatter()
      formatter.locale = locale
      formatter.timeZone = timeZone
      formatter.setLocalizedDateFormatFromTemplate("MMyyyy")
      return formatter.string(from: period.start)
    }

    private func summary(for timeZoneIdentifier: String) -> String {
      let month = monthLabel(for: timeZoneIdentifier)
      let total = fixture(timeZoneIdentifier: timeZoneIdentifier)?
        .currencies["VND"]?.totalMinorUnits
      return "\(month)|\(total.map(String.init) ?? "incomplete")"
    }

    private func fixture(timeZoneIdentifier: String) -> SyntheticForecastFixtureAssembler.Result? {
      do {
        let period = try SyntheticForecastPeriod.current(
          asOf: Self.asOf, timeZoneIdentifier: timeZoneIdentifier)
        let payment = SyntheticForecast.Source(id: UUID(), version: 1)
        let estimate = SyntheticForecast.Source(id: UUID(), version: 1)
        let record = LedgerValue(
          minorUnits: 400_000, currencyCode: "VND", direction: .outflow, meaning: .expense,
          amountConfirmed: true, directionConfirmed: true, meaningConfirmed: true,
          category: nil, categoryConfirmed: false, accountID: nil, accountConfirmed: false,
          sourceID: nil, sourceConfirmed: false, occurredAt: period.asOf)
        let snapshot = LedgerRepository.SyntheticForecastLedgerSnapshot(
          states: [payment: .current], currentValues: [payment: record])
        let actual = SyntheticForecast.Actual(
          id: payment.id,
          entry: .init(
            amount: try Money(minorUnits: record.minorUnits, currencyCode: record.currencyCode),
            direction: .outflow, meaning: .expense, amountConfirmed: true,
            directionConfirmed: true, meaningConfirmed: true),
          settledOccurrence: nil, sources: [payment])
        let inputs = LedgerRepository.SyntheticForecastLedgerInputs(
          period: period, snapshot: snapshot, actual: [actual], unavailableSources: [],
          futureDatedSources: [])
        let occurrence = UUID()
        let candidate = SyntheticForecast.Candidate(
          id: UUID(), amount: try Money(minorUnits: 1_000_000, currencyCode: "VND"),
          sources: [estimate], assumptions: [])
        let decision = SyntheticForecast.Source(id: UUID(), version: 1)
        return try SyntheticForecastFixtureAssembler.calculate(
          inputs: inputs,
          remaining: [
            .init(
              occurrence: occurrence, currencyCode: "VND", candidates: [candidate],
              selectedCandidate: candidate.id)
          ],
          payments: [
            .init(
              source: payment,
              decision: .init(
                source: decision, payment: payment,
                estimates: [
                  .init(occurrence: occurrence, candidate: candidate.id, sources: [estimate])
                ],
                allocations: [.init(occurrence: occurrence, minorUnits: 400_000)]))
          ],
          otherSourceStates: [estimate: missingEstimate ? .missing : .current, decision: .current],
          completeness: .init(matches: true, coverage: true))
      } catch {
        return nil
      }
    }
  }
#endif
