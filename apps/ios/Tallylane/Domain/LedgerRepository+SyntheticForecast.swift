import Foundation
import GRDB

#if DEBUG
  extension LedgerRepository {
    /// A point-in-time view of synthetic ledger records, not an estimate registry.
    struct SyntheticForecastLedgerSnapshot {
      let states: [SyntheticForecast.Source: SyntheticForecast.SourceState]
      let currentValues: [SyntheticForecast.Source: LedgerValue]
    }

    struct SyntheticForecastLedgerInputs {
      let period: SyntheticForecastPeriod
      let snapshot: SyntheticForecastLedgerSnapshot
      let actual: [SyntheticForecast.Actual]
      let unavailableSources: [SyntheticForecast.Source]
      let futureDatedSources: [SyntheticForecast.Source]

      var needsReview: Bool { !unavailableSources.isEmpty || !futureDatedSources.isEmpty }

      /// Settlement matching is not wired here, so this cannot emit a forecast total.
      func calculateActuals() throws -> [String: SyntheticForecast.CurrencyResult] {
        try SyntheticForecast.calculate(
          actual: actual, remaining: [], coverageComplete: false, sourceStates: snapshot.states)
      }
    }

    func syntheticForecastLedgerSnapshot(sources: [SyntheticForecast.Source]) throws
      -> SyntheticForecastLedgerSnapshot
    {
      try queue.read { connection in
        var states: [SyntheticForecast.Source: SyntheticForecast.SourceState] = [:]
        var values: [SyntheticForecast.Source: LedgerValue] = [:]
        for source in sources {
          guard source.version > 0 else {
            states[source] = .missing
            continue
          }
          let key = source.id.uuidString
          if let row = try Row.fetchOne(
            connection, sql: "SELECT version, value FROM records WHERE id = ?", arguments: [key])
          {
            let version: Int64 = row["version"]
            if source.version == version {
              let data: Data = row["value"]
              values[source] = try decode(data)
              states[source] = .current
            } else {
              states[source] = source.version < version ? .stale : .missing
            }
          } else if try String.fetchOne(
            connection, sql: "SELECT id FROM tombstones WHERE id = ?", arguments: [key]) != nil
          {
            states[source] = .deleted
          } else {
            states[source] = .missing
          }
        }
        return SyntheticForecastLedgerSnapshot(states: states, currentValues: values)
      }
    }

    /// Derives unlinked actuals from the same synthetic snapshot and reporting month.
    func syntheticForecastLedgerInputs(
      sources: [SyntheticForecast.Source], period: SyntheticForecastPeriod
    ) throws -> SyntheticForecastLedgerInputs {
      let snapshot = try syntheticForecastLedgerSnapshot(sources: sources)
      var actual: [SyntheticForecast.Actual] = []
      var unavailable: [SyntheticForecast.Source] = []
      var future: [SyntheticForecast.Source] = []
      var seen = Set<SyntheticForecast.Source>()
      for source in sources where seen.insert(source).inserted {
        guard snapshot.states[source] == .current, let value = snapshot.currentValues[source] else {
          unavailable.append(source)
          continue
        }
        guard period.contains(value.occurredAt) else { continue }
        guard value.occurredAt <= period.asOf else {
          future.append(source)
          continue
        }
        actual.append(
          SyntheticForecast.Actual(
            id: source.id,
            entry: Spending.Entry(
              amount: try Money(minorUnits: value.minorUnits, currencyCode: value.currencyCode),
              direction: value.direction == .outflow ? .outflow : .inflow,
              meaning: spendingMeaning(value.meaning),
              amountConfirmed: value.amountConfirmed && value.minorUnits > 0,
              directionConfirmed: value.directionConfirmed,
              meaningConfirmed: value.meaningConfirmed, category: value.category),
            settledOccurrence: nil, sources: [source]))
      }
      return SyntheticForecastLedgerInputs(
        period: period, snapshot: snapshot, actual: actual, unavailableSources: unavailable,
        futureDatedSources: future)
    }
  }
#endif
