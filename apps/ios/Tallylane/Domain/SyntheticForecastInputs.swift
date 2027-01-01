#if DEBUG
  extension SyntheticForecast {
    /// A point-in-time view of synthetic transaction records, not an estimate registry.
    struct LedgerSnapshot {
      let states: [SyntheticForecast.Source: SyntheticForecast.SourceState]
      let currentValues: [SyntheticForecast.Source: LedgerValue]
    }

    struct LedgerInputs {
      let period: SyntheticForecastPeriod
      let snapshot: LedgerSnapshot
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
  }
#endif
