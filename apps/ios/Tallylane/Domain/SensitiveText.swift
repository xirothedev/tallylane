import Foundation

/// Keeps one-time codes and passwords out of anything the app reads from an image.
enum SensitiveText {
  static func normalize(_ text: String) -> String {
    text.precomposedStringWithCanonicalMapping
      .split(whereSeparator: { $0.isWhitespace })
      .joined(separator: " ")
  }

  /// A deny-list is a heuristic, not a guarantee, but a match is never recorded.
  static func containsSensitiveCode(_ text: String) -> Bool {
    // Fold so that a mixed spelling such as "Mã xac thuc" is still recognized.
    let folded = text.folding(
      options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "vi_VN"))
    if folded.range(of: #"\botp\b"#, options: .regularExpression) != nil { return true }
    return markers.contains { folded.contains($0) }
  }

  // "otp" is checked with word boundaries separately, so "Hotpot" is not a code.
  private static let markers = [
    "mã xác thực", "ma xac thuc", "mã xác nhận", "ma xac nhan", "mã xác minh",
    "ma xac minh", "mã kích hoạt", "ma kich hoat", "mã bảo mật", "ma bao mat", "mã đăng nhập",
    "ma dang nhap", "mật khẩu", "mat khau", "mật mã", "mat ma", "nhập mã", "nhap ma",
    "verification code", "one-time", "passcode", "password",
  ]
}
