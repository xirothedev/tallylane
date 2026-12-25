import Foundation

/// Deterministic complexity assessment for deciding whether to spawn an Agent thread.
///
/// A step is one distinct unit of work: gathering sources, comparing, calculating,
/// producing an Artifact, asking for approval, summarizing, or configuring a run.
/// The model may propose a step count; this classifier remains the authority.
public enum ComplexityClassifier {
  /// Owner starting threshold: three or more steps create an Agent thread.
  public static let threadStepThreshold = 3

  /// Assessment.
  public struct Assessment: Equatable, Sendable {
    /// Step Count.
    public let stepCount: Int
    /// Steps.
    public let steps: [String]
    /// Model Step Count.
    public let modelStepCount: Int?
    /// Should Create Thread.
    public var shouldCreateThread: Bool { stepCount >= threadStepThreshold }
  }

  /// Assess.
  public static func assess(prompt: String, modelStepCount: Int? = nil) -> Assessment {
    let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
    let numbered = numberedSteps(in: text)
    let sequential = sequentialClauses(in: text)
    let comma = commaClauses(in: text)
    let operations = operationSteps(in: text)
    let candidates = [numbered, sequential, comma, operations]
    let steps = candidates.max(by: { $0.count < $1.count }) ?? []
    let deterministic = max(steps.count, 1)
    // The model cannot raise a simple request over the threshold by itself.
    let validated =
      if let modelStepCount, modelStepCount > deterministic, deterministic >= 2 {
        min(modelStepCount, deterministic + 1)
      } else {
        deterministic
      }
    let resolvedSteps =
      steps.isEmpty ? [text.isEmpty ? "unspecified" : text] : Array(steps.prefix(validated))
    return Assessment(
      stepCount: max(validated, resolvedSteps.count), steps: resolvedSteps,
      modelStepCount: modelStepCount)
  }

  private static func numberedSteps(in text: String) -> [String] {
    text.split(whereSeparator: \.isNewline).compactMap { line in
      let trimmed = line.trimmingCharacters(in: .whitespaces)
      guard let match = trimmed.range(of: #"^\d+[\.\)]\s+"#, options: .regularExpression) else {
        return nil
      }
      let title = String(trimmed[match.upperBound...]).trimmingCharacters(in: .whitespaces)
      return title.isEmpty ? nil : title
    }
  }

  private static func sequentialClauses(in text: String) -> [String] {
    let separators = [" rồi ", " sau đó ", " then ", " and then ", "; "]
    var parts = [text]
    for separator in separators {
      parts = parts.flatMap { $0.components(separatedBy: separator) }
    }
    return
      parts
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { $0.count >= 8 }
  }

  private static func commaClauses(in text: String) -> [String] {
    let parts =
      text
      .replacingOccurrences(of: " rồi ", with: ",")
      .replacingOccurrences(of: " then ", with: ",")
      .split(separator: ",")
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { $0.count >= 8 }
    return parts.count >= 2 ? parts : []
  }

  private static func operationSteps(in text: String) -> [String] {
    let lowered = text.lowercased()
    let catalog: [(String, [String])] = [
      ("gather", ["thu thập", "liệt kê", "xem ", "đọc ", "list ", "gather", "look up", "fetch"]),
      ("compare", ["đối chiếu", "so sánh", "compare", "reconcile"]),
      ("calculate", ["tính ", "tổng ", "calculate", "total ", "forecast"]),
      ("artifact", ["tài liệu", "bảng tính", "biểu đồ", "artifact", "document", "sheet", "chart"]),
      ("confirm", ["hỏi ", "duyệt", "phê duyệt", "approve", "ask the user", "confirm"]),
      ("summarize", ["tóm tắt", "báo cáo", "summarize", "report "]),
      ("automate", ["tự động hóa", "automation", "lịch chạy"]),
    ]
    return catalog.compactMap { name, needles in
      needles.contains(where: { lowered.contains($0) }) ? name : nil
    }
  }
}
