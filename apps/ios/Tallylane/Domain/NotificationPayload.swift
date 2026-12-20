import Foundation

/// Validation for notification text delivered by Shortcuts.
///
/// Notification text is attacker-controlled: whoever sends money writes the memo. Ported from
/// my-money-went-bot (MIT), `handlers/noti_payload.py`.
enum NotificationPayload {
  static let fieldMaxCharacters = 200

  enum ValidationError: Error, Equatable {
    case fieldTooLong(String)
    case invalidLabel(String)
  }

  /// Keeps newline, turns other whitespace controls into spaces, and drops the remaining control
  /// characters.
  ///
  /// Lone surrogates cannot exist in a Swift String.
  static func cleanText(_ value: String) -> String {
    let normalized = value.replacingOccurrences(of: "\r\n", with: "\n")
    var result = ""
    for scalar in normalized.unicodeScalars {
      switch scalar.value {
      case 0x0A, 0x0D, 0x85: result.append("\n")
      case 0x09, 0x0B, 0x0C: result.append(" ")
      default:
        if scalar.properties.generalCategory == .control { continue }
        result.unicodeScalars.append(scalar)
      }
    }
    return result
  }

  /// True for a bank name or a package id: it starts with a letter, holds only letters, digits,
  /// dots, hyphens and underscores, and has no run of 4 digits.
  static func looksLikeLabel(_ value: String, maxCharacters: Int = 40) -> Bool {
    guard (1...maxCharacters).contains(value.count) else { return false }
    let pattern = "^[A-Za-z][A-Za-z0-9_-]*(?:\\.[A-Za-z0-9_-]+)*$"
    guard value.range(of: pattern, options: .regularExpression) != nil else { return false }
    return value.range(of: "[0-9]{4}", options: .regularExpression) == nil
  }

  static func validateLabel(_ name: String, _ value: String) throws {
    guard looksLikeLabel(value) else { throw ValidationError.invalidLabel(name) }
  }

  static func validateField(_ name: String, _ value: String) throws {
    guard value.count <= fieldMaxCharacters else { throw ValidationError.fieldTooLong(name) }
  }
}
