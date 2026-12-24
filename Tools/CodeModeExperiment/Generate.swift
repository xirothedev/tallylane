import Foundation
import FoundationModels

@Generable
struct CodeSample {
  @Guide(
    description:
      "A JavaScript program, not JSON. It uses the supplied tool function and ends in an "
      + "expression."
  )
  var javascript: String
}

@main
struct GenerateFourth {
  static func main() async throws {
    let model = SystemLanguageModel.default
    guard case .available = model.availability else {
      FileHandle.standardError.write(Data("MODEL_UNAVAILABLE: \(model.availability)\n".utf8))
      return
    }
    let session = LanguageModelSession(
      model: model,
      instructions: """
        Write JavaScript using the example as a pattern. tool is a synchronous
        host function, not a library. It takes a tool name and JSON string and
        returns a JSON string. Never calculate or guess any amount.
        """
    )
    let response = try await session.respond(
      to: """
        Example for one ID x:
        const r = JSON.parse(tool("sum", JSON.stringify({ids: ["x"]})));
        r.total;

        Now write a program for two IDs a and b. Its final expression is r.total.
        """,
      generating: CodeSample.self,
      options: GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 256))
    print(response.content.javascript)
  }
}
