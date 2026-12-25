import Foundation

/// Kind of Artifact stored in the personal workspace.
public enum ArtifactKind: String, Codable, CaseIterable, Sendable {
  case document
  case sheet
  case slide
  case chart
  case image

  /// Localization key for the kind name.
  public var titleKey: String { "artifact.kind.\(rawValue)" }

  /// SF Symbol used when no product glyph exists.
  public var symbol: String {
    switch self {
    case .document: "doc.text"
    case .sheet: "tablecells"
    case .slide: "rectangle.on.rectangle"
    case .chart: "chart.bar"
    case .image: "photo"
    }
  }
}

/// One tab inside an Artifact.
public struct ArtifactTab: Identifiable, Codable, Equatable, Sendable {
  /// Stable identifier.
  public let id: UUID
  /// Tab title.
  ///
  /// Empty means the localized default tab name.
  public var title: String
  /// Tab body.
  public var body: String

  /// Creates a value.
  public init(id: UUID = UUID(), title: String = "", body: String = "") {
    self.id = id
    self.title = title
    self.body = body
  }
}

extension PersonalDocument {
  /// Fills Artifact fields that older Document snapshots do not store.
  public mutating func normalizeArtifactContent() {
    if tabs.isEmpty {
      tabs = [ArtifactTab(body: body)]
    } else if body.isEmpty {
      body = tabs[0].body
    } else if tabs.count == 1, tabs[0].body != body {
      tabs[0].body = body
    }
  }

  /// Text searched by the Artifacts library and global Search.
  public func matchesSearch(_ needle: String) -> Bool {
    if title.localizedStandardContains(needle) { return true }
    if body.localizedStandardContains(needle) { return true }
    if summary.localizedStandardContains(needle) { return true }
    return tabs.contains {
      $0.title.localizedStandardContains(needle) || $0.body.localizedStandardContains(needle)
    }
  }

  /// Body shown for one tab, falling back to the legacy Document body.
  public func body(forTab id: UUID?) -> String {
    if let id, let tab = tabs.first(where: { $0.id == id }) { return tab.body }
    return tabs.first?.body ?? body
  }
}

/// Starter body for a newly created Artifact kind.
public func artifactStarterBody(for kind: ArtifactKind) -> String {
  switch kind {
  case .document, .image: ""
  case .sheet: "Column A,Column B\n,"
  case .slide: "# Slide 1\n\n---\n\n# Slide 2"
  case .chart: "Label,Value\nA,1\nB,2"
  }
}
