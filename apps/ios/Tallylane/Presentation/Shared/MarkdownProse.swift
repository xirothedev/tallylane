import SwiftUI

/// Foundation parses the Markdown.
///
/// SwiftUI supplies the typography and block layout.
struct MarkdownProse: View {
  let markdown: String

  init(_ markdown: String) { self.markdown = markdown }

  var body: some View {
    let blocks = Self.blocks(markdown)
    VStack(alignment: .leading, spacing: 10) {
      ForEach(blocks.indices, id: \.self) { index in
        blockView(blocks[index])
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  static func plainText(_ markdown: String) -> String {
    blocks(markdown).map { block in
      (block.marker.map { "\($0) " } ?? "") + String(block.text.characters)
    }.joined(separator: "\n\n")
  }

  private struct Block {
    var text: AttributedString
    var components: [PresentationIntent.Kind] = []
    var marker: String?
    var listDepth = 0
  }

  private static func blocks(_ markdown: String) -> [Block] {
    guard
      let parsed = try? AttributedString(
        markdown: markdown, options: .init(interpretedSyntax: .full))
    else { return [Block(text: AttributedString(markdown))] }
    var blocks: [Block] = []
    var seenItems = Set<Int>()
    for (intent, range) in parsed.runs[\.presentationIntent] {
      let components = intent?.components ?? []
      let items = components.filter {
        if case .listItem = $0.kind { return true }
        return false
      }
      var marker: String?
      if let item = items.first, seenItems.insert(item.identity).inserted,
        case .listItem(let ordinal) = item.kind
      {
        let parent = components.drop(while: { $0.identity != item.identity }).dropFirst().first
        if case .orderedList? = parent?.kind {
          marker = "\(ordinal)."
        } else {
          marker = "•"
        }
      }
      blocks.append(
        Block(
          text: AttributedString(parsed[range]), components: components.map(\.kind),
          marker: marker, listDepth: items.count))
    }
    return blocks
  }

  @ViewBuilder private func blockView(_ block: Block) -> some View {
    let text = Text(block.text).lineSpacing(3)
    switch block.components.first {
    case .header(let level):
      text
        .font(level <= 2 ? .title3.weight(.semibold) : .headline)
        .padding(.top, 4)
        .accessibilityAddTraits(.isHeader)
    case .codeBlock:
      text
        .font(.subheadline.monospaced())
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: 10))
    default:
      if block.listDepth > 0 {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          Text(verbatim: block.marker ?? " ")
            .foregroundStyle(PrototypeTheme.secondaryText)
          text
        }
        .padding(.leading, CGFloat(block.listDepth - 1) * 16)
      } else if block.components.contains(.blockQuote) {
        text
          .foregroundStyle(PrototypeTheme.secondaryText)
          .padding(.leading, 10)
          .background(alignment: .leading) {
            RoundedRectangle(cornerRadius: 1)
              .fill(PrototypeTheme.separator)
              .frame(width: 2)
          }
      } else {
        text
      }
    }
  }
}
