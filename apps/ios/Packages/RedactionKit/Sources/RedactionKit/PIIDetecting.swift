import Foundation
import NewmeanPII

/// Detects sensitive spans in text.
public protocol PIIDetecting: Sendable {
  /// Returns the sensitive spans found in `text`.
  func detect(_ text: String) async throws -> [DetectedSpan]
}

/// Bridges Apple's on-device multilingual model into `DetectedSpan`.
///
/// The model is loaded once per instance; model files may be bundled by passing `modelDirectory`,
/// otherwise the package downloads them once.
public actor NewmeanPIIDetector: PIIDetecting {
  private let size: PIISize
  private let modelDirectory: URL?
  private var redactor: PIIRedactor?

  /// Creates a detector for the given model size and optional bundled model directory.
  public init(size: PIISize = .medium, modelDirectory: URL? = nil) {
    self.size = size
    self.modelDirectory = modelDirectory
  }

  /// Returns model spans mapped onto `DetectedSpan`.
  public func detect(_ text: String) async throws -> [DetectedSpan] {
    let redactor = try await redactorInstance()
    let spans = try await redactor.detect(text)
    return spans.map {
      DetectedSpan(
        range: $0.range,
        label: RedactionLabel(newmeanLabel: String(describing: $0.label)),
        source: .model)
    }
  }

  private func redactorInstance() async throws -> PIIRedactor {
    if let redactor { return redactor }
    let loaded = try await PIIRedactor(size: size, modelDirectory: modelDirectory)
    redactor = loaded
    return loaded
  }
}
