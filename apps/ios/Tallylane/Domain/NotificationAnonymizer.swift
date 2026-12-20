import Foundation

/// Pure text anonymizer for notification fixtures, ported from my-money-went-bot (MIT,
/// `scripts/noti_anonymise.py`).
///
/// Heuristics, not a guarantee: a person must read every fixture before it is committed. Rewritten:
/// account/card/phone numbers keep their last 4 digits, person names in memos become NGUYEN VAN A,
/// balances after SD/Số dư/Balance keep their format with every digit replaced by 9, and the local
/// part of an e-mail address becomes ***. Kept on purpose: transaction amounts, dates and bank
/// reference codes. Known gaps inherited from upstream: a signed balance, an ambiguous family name
/// used as an ordinary word without Van/Thi and not written in capitals, lowercase names, unlisted
/// family names, and names sharing a memo word are not masked.
nonisolated enum NotificationAnonymizer {
  static let namePlaceholder = "NGUYEN VAN A"

  private static let familyNames: Set<String> = [
    "nguyen", "tran", "le", "pham", "hoang", "huynh", "phan", "vu", "vo", "dang", "bui",
    "ngo", "duong", "ly", "truong", "doan", "trinh", "luong", "dinh", "dao", "luu", "phung",
    "vuong", "quach", "kieu", "nghiem",
  ]
  private static let ambiguousFamilyNames: Set<String> = [
    "do", "ho", "ha", "mai", "lam", "cao", "thai", "ta", "to", "chau",
  ]
  private static var allFamilyNames: Set<String> { familyNames.union(ambiguousFamilyNames) }
  private static let middleNames: Set<String> = ["van", "thi"]
  private static let notANameBeforeMiddle: Set<String> = ["sieu"]
  private static let memoWords: Set<String> = [
    "chuyen", "tien", "ck", "gui", "thanh", "toan", "nap", "rut", "tra", "mua", "cho",
    "tu", "den", "vao", "ra", "nhan", "dong", "phi", "ngay", "luong", "hoan", "dat", "noi",
  ]
  private static let maxNameWords = 4
  private static let keptDigits = 4
  private static let balanceReach = 60

  private static let balanceLabelPattern =
    #"(?<!bien dong "#
    + #")\b(?:sd|sdc|sdck|sdkd|so\s+du|balance|bal|du\s+no|han\s+muc|kha\s+dung|available|avail)"#
    + #"\b"#
  private static let deltaWordsPattern = #"\b(?:tang|giam|thay\s+doi|bien\s+dong)\b"#
  private static let figureTokenPattern = #"[0-9*x•][0-9*x•.,]*"#
  private static let moneyFigurePattern = #"^(?:\d{1,3}(?:[.,]\d{3})+|\d{4,})(?:[.,]\d{1,2})?$"#
  private static let longDigitsPattern = #"(?<!\w)\d{10,}(?!\w)(?!\s?(?:vnd|dong|d)\b)"#
  private static let refLabelBeforePattern =
    #"(?:ma\s+gd|ma\s+giao\s+dich|ma\s+tham\s+chieu|so\s+tham\s+chieu|"#
    + #"ref(?:erence)?|trace|so\s+ct|ma\s+tra\s+cuu)\W*$"#

  static func anonymize(_ text: String) -> String {
    var result = maskEmailAddresses(text)
    result = maskPersonNames(result)
    result = maskAccountNumbers(result)
    result = maskBalances(result)
    return result
  }

  struct AnonymizedPayload: Equatable {
    let title: String
    let subtitle: String
    let body: String
    let sender: String
  }

  /// Anonymizes every text field of a capture payload, not just the body.
  static func anonymizePayload(
    title: String, subtitle: String, body: String, sender: String
  ) -> AnonymizedPayload {
    AnonymizedPayload(
      title: anonymize(title), subtitle: anonymize(subtitle), body: anonymize(body),
      sender: anonymize(sender))
  }

  /// Lowercases and strips diacritics, one output scalar per input scalar, so a match found in the
  /// folded copy applies at the same offsets in the original.
  static func fold(_ text: String) -> String {
    var result = String.UnicodeScalarView()
    for scalar in text.unicodeScalars {
      let lower = String(scalar).lowercased()
      let first = lower.decomposedStringWithCanonicalMapping.unicodeScalars.first ?? scalar
      result.append(first.value == 0x111 ? "d" : first)
    }
    return String(result)
  }

  // MARK: - Matching on the folded copy

  private static func edit(
    _ pattern: String, in text: String,
    replace: (_ match: NSTextCheckingResult, _ token: String, _ folded: NSString) -> String
  ) -> String {
    let folded = fold(text)
    guard let regex = try? NSRegularExpression(pattern: pattern),
      folded.utf16.count == text.utf16.count
    else { return text }
    let foldedText = folded as NSString
    let matches = regex.matches(
      in: folded, range: NSRange(location: 0, length: foldedText.length))
    guard !matches.isEmpty else { return text }
    let original = text as NSString
    var output = ""
    var cursor = 0
    for match in matches where match.range.location >= cursor {
      output += original.substring(
        with: NSRange(location: cursor, length: match.range.location - cursor))
      output += replace(match, original.substring(with: match.range), foldedText)
      cursor = match.range.location + match.range.length
    }
    output += original.substring(from: cursor)
    return output
  }

  // MARK: - E-mail

  static func maskEmailAddresses(_ text: String) -> String {
    edit(#"(?<![\w.+-])[\w.+-]+(?=@[\w-]+\.)"#, in: text) { _, _, _ in "***" }
  }
}

nonisolated extension NotificationAnonymizer {
  // MARK: - Names

  static func maskPersonNames(_ text: String) -> String {
    let folded = fold(text)
    guard folded.utf16.count == text.utf16.count,
      let wordRegex = try? NSRegularExpression(pattern: #"[\p{L}]+"#)
    else { return text }
    let original = text as NSString
    let foldedText = folded as NSString
    let words = wordRegex.matches(
      in: folded, range: NSRange(location: 0, length: foldedText.length))
    guard !words.isEmpty else { return text }
    let labels = balanceLabelStarts(foldedText)
    let scanner = NameScanner(
      words: words, original: original, folded: foldedText, labels: labels)

    var output = ""
    var position = 0
    var index = 0
    while index < words.count {
      let first = foldedText.substring(with: words[index].range)
      var end = index
      if scanner.startsAName(index) {
        end = scanner.end(of: index, allCaps: false)
      }
      if end - index < 2, scanner.isUppercaseWord(index), allFamilyNames.contains(first) {
        end = scanner.end(of: index, allCaps: true)
      }
      if end - index >= 2 {
        output += original.substring(
          with: NSRange(location: position, length: words[index].range.location - position))
        output += namePlaceholder
        let last = words[end - 1].range
        position = last.location + last.length
        index = end
        continue
      }
      index += 1
    }
    output += original.substring(from: position)
    return output
  }

  private struct NameScanner {
    let words: [NSTextCheckingResult]
    let original: NSString
    let folded: NSString
    let labels: Set<Int>

    func startsAName(_ index: Int) -> Bool {
      guard isUppercaseWord(index) else { return false }
      let word = folded.substring(with: words[index].range)
      if familyNames.contains(word) { return true }
      let followedByMiddle =
        capitalisedAfter(index) && index + 1 < words.count
        && middleNames.contains(folded.substring(with: words[index + 1].range))
      if ambiguousFamilyNames.contains(word) { return followedByMiddle }
      let notAName = notANameBeforeMiddle.union(memoWords)
      return followedByMiddle && !notAName.contains(word) && capitalisedAfter(index + 1)
    }

    func end(of index: Int, allCaps: Bool) -> Int {
      var next = index + 1
      while next < words.count, next - index < maxNameWords {
        let previousEnd = words[next - 1].range.location + words[next - 1].range.length
        let gap = NSRange(location: previousEnd, length: words[next].range.location - previousEnd)
        guard original.substring(with: gap) == " " else { break }
        let word = folded.substring(with: words[next].range)
        let raw = original.substring(with: words[next].range)
        let capital =
          allCaps
          ? raw.allSatisfy({ !$0.isLetter || $0.isUppercase }) : raw.first?.isUppercase == true
        if !capital || memoWords.contains(word) || labels.contains(words[next].range.location) {
          break
        }
        next += 1
        if word.count == 1 { break }
      }
      return next
    }

    func capitalisedAfter(_ index: Int) -> Bool {
      guard index + 1 < words.count else { return false }
      let end = words[index].range.location + words[index].range.length
      let gap = NSRange(location: end, length: words[index + 1].range.location - end)
      guard original.substring(with: gap) == " " else { return false }
      return isUppercaseWord(index + 1)
    }

    func isUppercaseWord(_ index: Int) -> Bool {
      original.substring(with: words[index].range).first?.isUppercase == true
    }
  }

}

nonisolated extension NotificationAnonymizer {
  // MARK: - Accounts

  static func maskAccountNumbers(_ text: String) -> String {
    var result = edit(#"(?<![\w*•])[0-9*x•]{4,}(?![\w*•])"#, in: text) { _, token, _ in
      let hasMask = token.contains { "*x•".contains($0) }
      let digits = token.filter(\.isNumber).count
      return hasMask && digits >= keptDigits ? keepLastDigits(token) : token
    }
    result = edit(
      #"\b(?:stk|tk|so\s+tk|so\s+tai\s+khoan|tai\s+khoan|acc(?:ount)?|a/c|card|visa|mastercar"#
        + #"d|the)(?:\b|(?<=tk)(?=\d))[\s:.]{0,3}(\d(?:[ .]?\d)*)(?!\d)(?!\s?(?:vnd|dong|d)\b)"#,
      in: result
    ) { match, token, _ in
      let nsText = token as NSString
      // Group ranges are relative to the whole text; rebase them onto this token.
      let group = match.range(at: 1)
      let relative = NSRange(
        location: group.location - match.range.location, length: group.length)
      guard relative.location >= 0, relative.location + relative.length <= nsText.length else {
        return token
      }
      return nsText.substring(to: relative.location)
        + keepLastDigits(nsText.substring(with: relative))
    }
    result = edit(longDigitsPattern, in: result) { match, token, folded in
      let before = folded.substring(
        with: NSRange(
          location: max(0, match.range.location - 30), length: min(30, match.range.location)))
      if before.range(of: refLabelBeforePattern, options: .regularExpression) != nil {
        return token
      }
      if before.range(of: balanceLabelPattern, options: .regularExpression) != nil {
        // This is a balance, not an account number: replace every digit.
        return token.map { $0.isNumber ? "9" : String($0) }.joined()
      }
      return keepLastDigits(token)
    }
    return result
  }

  private static func keepLastDigits(_ token: String) -> String {
    let characters = Array(token)
    var kept = 0
    while kept < min(keptDigits, characters.count),
      characters[characters.count - 1 - kept].isNumber
    { kept += 1 }
    let cut = characters.count - kept
    let masked = characters[..<cut].map { $0.isNumber ? "*" : String($0) }.joined()
    return masked + String(characters[cut...])
  }

  // MARK: - Balances

  static func maskBalances(_ text: String) -> String {
    rewriteBalances(text) { figure in
      figure.map { $0.isNumber ? "9" : String($0) }.joined()
    }
  }

  static func removeBalances(_ text: String) -> String {
    rewriteBalances(text) { _ in "" }
  }

  private static func rewriteBalances(_ text: String, replace: (String) -> String) -> String {
    let folded = fold(text)
    guard folded.utf16.count == text.utf16.count else { return text }
    let spans = balanceFigureSpans(folded)
    guard !spans.isEmpty else { return text }
    let original = text as NSString
    var output = ""
    var cursor = 0
    for span in spans {
      output += original.substring(with: NSRange(location: cursor, length: span.location - cursor))
      output += replace(original.substring(with: span))
      cursor = span.location + span.length
    }
    output += original.substring(from: cursor)
    return output
  }

  private static func balanceLabelStarts(_ folded: NSString) -> Set<Int> {
    guard let labels = try? NSRegularExpression(pattern: balanceLabelPattern) else { return [] }
    return Set(
      labels.matches(in: folded as String, range: NSRange(location: 0, length: folded.length))
        .compactMap { match in
          let end = match.range.location + match.range.length
          let reach = min(end + balanceReach, folded.length)
          let after = folded.substring(with: NSRange(location: end, length: reach - end))
          return after.range(of: #"[^\n\d]{0,60}\d"#, options: .regularExpression) != nil
            ? match.range.location : nil
        })
  }

  private static func balanceFigureSpans(_ folded: String) -> [NSRange] {
    let foldedText = folded as NSString
    guard let labels = try? NSRegularExpression(pattern: balanceLabelPattern),
      let figures = try? NSRegularExpression(pattern: figureTokenPattern),
      let deltas = try? NSRegularExpression(pattern: deltaWordsPattern)
    else { return [] }
    var spans: Set<NSRange> = []
    for label in labels.matches(in: folded, range: NSRange(location: 0, length: foldedText.length))
    {
      var position = label.range.location + label.range.length
      let stop = min(foldedText.length, position + balanceReach)
      while position < stop {
        let searchRange = NSRange(location: position, length: stop - position)
        guard let token = figures.firstMatch(in: folded, range: searchRange) else { break }
        let between = foldedText.substring(
          with: NSRange(location: position, length: token.range.location - position))
        if between.contains("\n") || between.contains("+") || between.contains("-")
          || deltas.firstMatch(
            in: between, range: NSRange(location: 0, length: (between as NSString).length)) != nil
        {
          break
        }
        var figure = foldedText.substring(with: token.range)
        while let last = figure.last, last == "." || last == "," { figure.removeLast() }
        let start = token.range.location
        let neighboursBefore =
          start > 0 ? foldedText.substring(with: NSRange(location: start - 1, length: 1)) : ""
        let end = start + figure.count
        let neighboursAfter =
          end < foldedText.length
          ? foldedText.substring(with: NSRange(location: end, length: 1)) : ""
        if figure.range(of: moneyFigurePattern, options: .regularExpression) != nil,
          neighboursBefore != "/", neighboursAfter != "/"
        {
          spans.insert(NSRange(location: start, length: figure.count))
          break
        }
        position = token.range.location + token.range.length
      }
    }
    return spans.sorted { $0.location < $1.location }
  }
}
