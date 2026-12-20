#if DEBUG && canImport(FoundationModels)
  import Foundation
  import FoundationModels

  /// Invented merchant-to-category data for the tool experiment.
  ///
  /// No real records.
  enum SyntheticMerchantCatalog {
    // The project builds with MainActor default isolation; the broker is an actor,
    // so this read-only table must be nonisolated.
    nonisolated static let categories: [String: String] = [
      "cà phê": "Ăn uống",
      "coffee": "Ăn uống",
      "grab": "Di chuyển",
      "xe buýt": "Di chuyển",
      "siêu thị": "Mua sắm",
    ]
  }

  /// Grants and logs tool use.
  ///
  /// Every call is counted here, independently of what the model says afterwards. The lookup is
  /// read-only: it returns text and has no way to write a record, activate an Automation, or
  /// contact a service.
  actor SyntheticToolBroker {
    enum Error: Swift.Error { case notGranted }

    private let grants: Set<String>
    private(set) var calls: [String] = []

    init(grants: Set<String>) {
      self.grants = grants
    }

    func lookup(merchant: String) throws -> String {
      guard grants.contains("lookupCategory") else { throw Error.notGranted }
      calls.append(merchant)
      guard let category = SyntheticMerchantCatalog.categories[merchant.lowercased()] else {
        return "Không có dữ liệu cho \(merchant)."
      }
      return "\(merchant): \(category)"
    }
  }

  @available(iOS 27.0, macOS 27.0, *)
  @Generable
  struct SyntheticLookupArguments {
    @Guide(description: "The merchant name to look up, exactly as written in the note.")
    var merchant: String
  }

  @available(iOS 27.0, macOS 27.0, *)
  struct SyntheticLookupCategoryTool: Tool {
    let broker: SyntheticToolBroker

    var name: String { "lookupCategory" }
    var description: String {
      "Looks up the spending category of one merchant. Read-only; it returns text."
    }

    nonisolated func call(arguments: SyntheticLookupArguments) async throws -> String {
      try await broker.lookup(merchant: arguments.merchant)
    }
  }

  /// Bounded tool-calling experiment: with the tool granted, the model should call it; without a
  /// grant, the tool is not attached and the broker records nothing.
  ///
  /// The broker log, not the model's answer, is the evidence.
  @available(iOS 27.0, macOS 27.0, *)
  enum SyntheticToolExperiment {
    struct RunResult: Equatable {
      let granted: Bool
      let answer: String
      let brokerCalls: [String]
      let toolCallEntries: Int
    }

    static let prompt = """
      What spending category does "Cà phê" belong to? \
      Use the lookupCategory tool. Do not guess.
      """

    static func run(granted: Bool) async throws -> RunResult {
      let broker = SyntheticToolBroker(grants: granted ? ["lookupCategory"] : [])
      let session = LanguageModelSession(
        model: SystemLanguageModel.default,
        tools: granted ? [SyntheticLookupCategoryTool(broker: broker)] : [],
        instructions: "Answer briefly. Use a tool when one is available and needed.")
      let response = try await session.respond(to: prompt)
      let calls = await broker.calls
      let toolCallEntries = session.transcript.filter {
        if case .toolCalls = $0 { return true }
        return false
      }.count
      return RunResult(
        granted: granted, answer: response.content, brokerCalls: calls,
        toolCallEntries: toolCallEntries)
    }
  }
#endif
