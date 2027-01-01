import CryptoKit
import Foundation
import ImageIO
import SwiftUI
import Vision

enum AgentPhotoReview: Equatable {
  nonisolated static let maximumImageBytes = 20_000_000
  case suggestion(amount: Int64, inflow: Bool?)
  case needsReview
  case sensitive

  struct Details: Equatable {
    var review: AgentPhotoReview
    var date: Date?
    var description: String?
  }

  nonisolated static func fingerprint(for data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
  }

  static func read(_ image: CGImage) async throws -> Self {
    try await readDetails(image).review
  }

  static func readDetails(_ image: CGImage) async throws -> Details {
    var request = RecognizeTextRequest()
    request.recognitionLevel = .accurate
    let vietnamese = Locale.Language(identifier: "vi-VT")
    if request.supportedRecognitionLanguages.contains(vietnamese) {
      request.recognitionLanguages = [vietnamese, Locale.Language(identifier: "en")]
    }
    request.automaticallyDetectsLanguage = true
    request.usesLanguageCorrection = false
    let observations = try await request.perform(on: image)
    let lines = observations.compactMap { $0.topCandidates(1).first?.string }
    return details(text: lines.joined(separator: "\n"))
  }

  static func review(text: String) -> Self {
    details(text: text).review
  }

  static func details(text: String) -> Details {
    if SensitiveText.containsSensitiveCode(text) { return Details(review: .sensitive) }
    let lines = normalizedReceiptLines(from: text)
    let detail = receiptDetailIndex(in: lines)
    let receipt = detail.map { Array(lines.dropFirst($0 + 1)) } ?? lines
    let date = receiptDate(in: receipt)
    let description = receiptDescription(in: receipt)
    let candidateLines = amountCandidateLines(in: lines, detail: detail)
    return amountSuggestion(
      in: candidateLines, detail: detail, date: date, description: description)
  }

  private static func normalizedReceiptLines(from text: String) -> [String] {
    text.split(whereSeparator: \.isNewline).map { line in
      SensitiveText.normalize(String(line))
        .replacingOccurrences(of: "−", with: "-")
        .replacingOccurrences(of: "–", with: "-")
    }
  }

  private static func receiptDetailIndex(in lines: [String]) -> Int? {
    lines.lastIndex { line in
      ["chi tiet giao dich", "giao dich thanh cong", "transaction details"].contains(fold(line))
    }
  }

  private static func amountCandidateLines(in lines: [String], detail: Int?) -> [String] {
    guard let detail else { return lines }
    // An open detail can overlay several transactions in the list behind it.
    // Search only its heading area, stopping at labeled metadata.
    return
      lines.dropFirst(detail + 1).prefix(9).prefix { line in
        !["thoi gian", "trang thai", "ma giao dich", "tong phi", "danh muc", "noi dung"]
          .contains { label in fold(line) == label || fold(line).hasPrefix(label + ":") }
      }.map { line in
        // Vision can read the currency glyph as d. Accept this only on a
        // standalone amount line inside a recognized transaction detail.
        line.replacingOccurrences(
          of: #"^([+-]?[0-9][0-9.,]*[ \t]*)[dD]$"#, with: "$1đ",
          options: .regularExpression)
      }
  }

  private static func amountSuggestion(
    in candidateLines: [String], detail: Int?, date: Date?, description: String?
  ) -> Details {
    let body = candidateLines.joined(separator: "\n")
    let matches = body.matches(
      of: /(?i)(?:^|[^\p{L}\p{N}.,+\-])([+\-]?)\h*([0-9][0-9.,]*)\h*(?:VND|₫|đ)(?!\p{L}|[0-9])/)
    let unresolved = Details(review: .needsReview, date: date, description: description)
    guard matches.count == 1, let match = matches.first else { return unresolved }
    if detail == nil, match.1.isEmpty,
      !candidateLines.contains(where: isDirectionLabel),
      !candidateLines.contains(where: { line in
        line.wholeMatch(of: /[0-9][0-9.,]*\h*(?:VND|₫|đ)/) != nil
      })
    {
      return unresolved
    }
    let text = String(match.2)
    let value =
      (try? AmountInput.parse(text, currencyCode: "VND", locale: .vietnamese))
      ?? (try? AmountInput.parse(text, currencyCode: "VND", locale: .english))
    guard let value, value.minorUnits > 0 else { return unresolved }
    return Details(
      review: .suggestion(
        amount: value.minorUnits, inflow: direction(in: candidateLines, sign: match.1)),
      date: date, description: description)
  }

  private static func direction(in candidateLines: [String], sign: Substring) -> Bool? {
    let labels = candidateLines.map(fold)
    let inflow = labels.contains("tien vao")
    let outflow = labels.contains("tien ra")
    let labeledDirection: Bool? = inflow == outflow ? nil : inflow
    let signDirection: Bool? = sign.isEmpty ? nil : sign == "+"
    if let labeledDirection, let signDirection, labeledDirection != signDirection {
      return nil
    }
    return signDirection ?? labeledDirection
  }

  private static func fold(_ line: String) -> String {
    line.folding(
      options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "vi_VN"))
  }

  private static func isDirectionLabel(_ line: String) -> Bool {
    ["tien vao", "tien ra"].contains(fold(line))
  }

  private static func receiptDate(in lines: [String]) -> Date? {
    let datePattern = /(?:^|[^\d])(\d{1,2})\/(\d{1,2})\/(\d{4}|\d{2})(?!\d)/
    let timePattern = /(?:^|[^\d])(\d{1,2}):(\d{2})(?::(\d{2}))?(?!\d)/
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .current
    var dates: Set<Date> = []
    for index in lines.indices {
      let line = lines[index]
      let labeled = ["thoi gian", "ngay giao dich", "date", "time"].contains {
        fold(line) == $0 || fold(line).hasPrefix($0 + ":")
      }
      // Date and time must appear together or immediately after an explicit receipt label.
      let text =
        labeled ? ([line] + lines.dropFirst(index + 1).prefix(2)).joined(separator: " ") : line
      let dateMatches = text.matches(of: datePattern)
      let timeMatches = text.matches(of: timePattern)
      guard dateMatches.count == 1, timeMatches.count == 1,
        let date = dateMatches.first, let time = timeMatches.first,
        let day = Int(date.1), let month = Int(date.2), let printedYear = Int(date.3),
        let hour = Int(time.1), let minute = Int(time.2)
      else { continue }
      let year = date.3.count == 2 ? 2000 + printedYear : printedYear
      let second = time.3.flatMap { Int($0) } ?? 0
      let units: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
      let components = DateComponents(
        year: year, month: month, day: day, hour: hour, minute: minute, second: second)
      if let value = calendar.date(from: components),
        calendar.dateComponents(units, from: value) == components
      {
        dates.insert(value)
      }
    }
    return dates.count == 1 ? dates.first : nil
  }

  private static func receiptDescription(in lines: [String]) -> String? {
    let labels = ["noi dung", "ghi chu", "description", "memo", "note"]
    let boundaries =
      labels + [
        "thoi gian", "ma giao dich", "tai khoan", "so tai khoan", "ten tai khoan",
        "tong phi", "trang thai", "danh muc", "time", "date", "reference", "status", "fee",
      ]
    func startsLabel(_ line: String, from candidates: [String]) -> Bool {
      candidates.contains { fold(line) == $0 || fold(line).hasPrefix($0 + ":") }
    }
    var descriptions: Set<String> = []
    for index in lines.indices where startsLabel(lines[index], from: labels) {
      let line = lines[index]
      let inline = line.split(separator: ":", maxSplits: 1).dropFirst().first.map(String.init) ?? ""
      let following = lines.dropFirst(index + 1).prefix(6).prefix {
        !startsLabel($0, from: boundaries) && $0.firstMatch(of: /\d{2}\/\d{2}\/\d{2}/) == nil
      }
      let value = SensitiveText.normalize(
        inline.isEmpty ? following.joined(separator: " ") : inline)
      if !value.isEmpty { descriptions.insert(String(value.prefix(500))) }
    }
    if descriptions.count == 1 { return descriptions.first }
    guard descriptions.isEmpty,
      lines.contains(where: { ["tu", "toi"].contains(fold($0)) })
    else { return nil }
    // MoMo's transfer confirmation can show the memo in quotes beneath the sender.
    let quoted = lines.compactMap { line -> String? in
      guard let match = line.wholeMatch(of: /[“"]([^”"]{1,500})[”"]/) else { return nil }
      return String(match.1)
    }
    return quoted.count == 1 ? quoted.first : nil
  }

  nonisolated static func image(from data: Data) -> CGImage? {
    guard data.count <= maximumImageBytes,
      let source = CGImageSourceCreateWithData(data as CFData, nil)
    else { return nil }
    let options: [CFString: Any] = [
      kCGImageSourceThumbnailMaxPixelSize: 2_400,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceCreateThumbnailFromImageAlways: true,
    ]
    guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    else { return nil }
    if thumbnail.bitsPerComponent == 8, thumbnail.colorSpace?.model == .rgb { return thumbnail }
    // Vision's image conversion is most reliable with a conventional RGB input.
    guard
      let context = CGContext(
        data: nil, width: thumbnail.width, height: thumbnail.height,
        bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else { return nil }
    let rect = CGRect(x: 0, y: 0, width: thumbnail.width, height: thumbnail.height)
    context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
    context.fill(rect)
    context.draw(thumbnail, in: rect)
    return context.makeImage()
  }
}

private struct SaveAgentImageDraftKey: EnvironmentKey {
  static let defaultValue: ((AgentPhotoReview.Details) async throws -> Void)? = nil
}

extension EnvironmentValues {
  var saveAgentImageDraft: ((AgentPhotoReview.Details) async throws -> Void)? {
    get { self[SaveAgentImageDraftKey.self] }
    set { self[SaveAgentImageDraftKey.self] = newValue }
  }
}
