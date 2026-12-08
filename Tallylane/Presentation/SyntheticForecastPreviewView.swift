#if DEBUG
  import SwiftUI

  /// A launch-argument-only fixture, with no persistent or user financial data.
  struct SyntheticForecastPreviewView: View {
    @State private var missingEstimate = true
    @State private var finished = false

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
              LabeledContent("forecast.month", value: "02/2025")
              LabeledContent("forecast.timezone", value: "Asia/Ho_Chi_Minh")
                .accessibilityIdentifier("forecast.timezone")
            }
            Section("forecast.summary") {
              if let output = fixture(), let vnd = output.currencies["VND"] {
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

    private func fixture() -> SyntheticForecastFixtureAssembler.Result? {
      do {
        let now = Date(timeIntervalSince1970: 1_739_595_600)
        let period = try SyntheticForecastPeriod.current(asOf: now)
        let payment = SyntheticForecast.Source(id: UUID(), version: 1)
        let estimate = SyntheticForecast.Source(id: UUID(), version: 1)
        let record = LedgerValue(
          minorUnits: 400_000, currencyCode: "VND", direction: .outflow, meaning: .expense,
          amountConfirmed: true, directionConfirmed: true, meaningConfirmed: true,
          category: nil, categoryConfirmed: false, accountID: nil, accountConfirmed: false,
          sourceID: nil, sourceConfirmed: false, occurredAt: now)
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
