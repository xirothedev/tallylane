#if DEBUG
  import Foundation

  /// Interprets names only.
  ///
  /// It neither reads nor changes files, and does not establish ownership, protection, schema
  /// validity, or the active intent.
  nonisolated enum ProbeRunInventory {
    enum InventoryError: Error { case ambiguous }

    static func soleRun(in names: [String]) throws -> UUID? {
      guard !names.isEmpty else { return nil }
      guard names.count == 1, let name = names.first, name.hasPrefix("probe-") else {
        throw InventoryError.ambiguous
      }
      let text = String(name.dropFirst("probe-".count))
      guard let id = UUID(uuidString: text), name == "probe-\(id.uuidString)" else {
        throw InventoryError.ambiguous
      }
      return id
    }
  }
#endif
