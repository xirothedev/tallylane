import SwiftUI
import TallylanePrototype

struct ArtifactBodyView: View {
  let document: PersonalDocument
  let tabID: UUID?

  var body: some View {
    let text = document.body(forTab: tabID)
    switch document.kind {
    case .document:
      if text.isEmpty {
        Text("artifact.body.empty").foregroundStyle(PrototypeTheme.secondaryText)
      } else {
        MarkdownProse(text).textSelection(.enabled)
      }
    case .sheet:
      ArtifactSheetPreview(text: text)
    case .slide:
      ArtifactSlidePreview(text: text)
    case .chart:
      ArtifactChartPreview(text: text)
    case .image:
      if text.isEmpty {
        Text("artifact.image.hint").foregroundStyle(PrototypeTheme.secondaryText)
      } else {
        MarkdownProse(text).textSelection(.enabled)
      }
    }
  }
}

private struct ArtifactSheetPreview: View {
  let text: String

  var body: some View {
    let rows = text.split(separator: "\n", omittingEmptySubsequences: false).map {
      $0.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
    }
    if rows.isEmpty {
      Text("artifact.body.empty").foregroundStyle(PrototypeTheme.secondaryText)
    } else {
      Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
        ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
          GridRow {
            ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
              Text(verbatim: cell)
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
          }
        }
      }
      .accessibilityIdentifier("artifact.preview.sheet")
    }
  }
}

private struct ArtifactSlidePreview: View {
  let text: String
  @State private var index = 0

  var body: some View {
    let slides = text.components(separatedBy: "\n---\n")
    if slides.isEmpty || text.isEmpty {
      Text("artifact.body.empty").foregroundStyle(PrototypeTheme.secondaryText)
    } else {
      let current = min(index, slides.count - 1)
      VStack(alignment: .leading, spacing: 12) {
        MarkdownProse(slides[current]).textSelection(.enabled)
        if slides.count > 1 {
          HStack {
            Button("artifact.slide.previous") { index = max(0, current - 1) }
              .disabled(current == 0)
            Spacer()
            Text(verbatim: "\(current + 1)/\(slides.count)")
              .font(.caption)
              .foregroundStyle(PrototypeTheme.secondaryText)
            Spacer()
            Button("artifact.slide.next") { index = min(slides.count - 1, current + 1) }
              .disabled(current == slides.count - 1)
          }
          .frame(minHeight: 44)
        }
      }
      .accessibilityIdentifier("artifact.preview.slide")
    }
  }
}

private struct ArtifactChartPreview: View {
  let text: String

  var body: some View {
    let points = chartPoints(text)
    if points.isEmpty {
      Text("artifact.chart.hint").foregroundStyle(PrototypeTheme.secondaryText)
    } else {
      let peak = max(points.map(\.value).max() ?? 1, 1)
      VStack(alignment: .leading, spacing: 10) {
        ForEach(points) { point in
          VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: point.label).font(.caption)
            GeometryReader { geometry in
              RoundedRectangle(cornerRadius: 4)
                .fill(PrototypeTheme.accent)
                .frame(width: geometry.size.width * point.value / peak, height: 10)
            }
            .frame(height: 10)
          }
        }
      }
      .accessibilityIdentifier("artifact.preview.chart")
    }
  }
}

private struct ArtifactChartPoint: Identifiable {
  let id: String
  let label: String
  let value: Double
}

private func chartPoints(_ text: String) -> [ArtifactChartPoint] {
  text.split(separator: "\n").dropFirst().compactMap { line in
    let parts = line.split(separator: ",", maxSplits: 1).map {
      $0.trimmingCharacters(in: .whitespaces)
    }
    guard parts.count == 2, let value = Double(parts[1]), value.isFinite, value >= 0
    else { return nil }
    return ArtifactChartPoint(id: parts[0], label: parts[0], value: value)
  }
}
