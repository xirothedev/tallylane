import RedactionKit

/// Redacts free text before it reaches diagnostics.
///
/// The reversible vault lives only for the duration of the call and is never logged or persisted.
enum RedactionProbe {
  static func redactForDiagnostics(_ text: String) -> String {
    let spans = DeterministicDetector().detect(in: text)
    let vault = RedactionVault()
    return vault.apply(spans: spans, to: text)
  }
}
