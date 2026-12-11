import Foundation

public struct ChatMentionQuery {
  public let search: String
  public let draftWithoutMention: String

  public init?(draft: String) {
    guard let marker = draft.range(of: "@", options: .backwards) else { return nil }
    if marker.lowerBound != draft.startIndex {
      let previous = draft[draft.index(before: marker.lowerBound)]
      guard previous.isWhitespace else { return nil }
    }
    let search = String(draft[marker.upperBound...])
    guard !search.contains(where: \.isNewline) else { return nil }
    self.search = search
    draftWithoutMention = String(draft[..<marker.lowerBound])
  }
}
