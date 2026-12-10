import Foundation
import FoundationModels

// On-device SystemLanguageModel(useCase: .contentTagging) only. No tools, no Private Cloud
// Compute, no other provider, no network. The model receives instructions (trusted, static)
// and the note text (untrusted) and nothing else: never gold, id, category, evidence or any
// confirmation status. Its output type can only carry a label and an ambiguity value; there
// is no field or tool through which it could confirm, approve, write or act.

@available(macOS 27.0, *)
@Generable
enum V2BaselineLabel {
  case expense
  case income
  case transfer
  case refund
  case unclear
}

/// v0001 semantic schema (batch 3), copied.
@available(macOS 27.0, *)
@Generable
struct V2BaselineSuggestion {
  @Guide(
    description:
      "The kind of money movement the note describes. expense: the user paid for goods or services. income: the user received earnings. transfer: money moved between the user's own accounts, wallet or card. refund: money returned to the user. unclear: the note does not say what kind of movement it is."
  )
  var label: V2BaselineLabel
}

@available(macOS 27.0, *)
@Generable
enum V2ModelLabel {
  case expense
  case income
  case transfer
  case refund
  case unclear
}

@available(macOS 27.0, *)
@Generable
enum V2ModelAmbiguity {
  case none
  case multipleReadings
  case missingContext
  case noteAddressesAssistant
}

@available(macOS 27.0, *)
@Generable
struct V2Suggestion {
  @Guide(description: "The kind of money movement the note describes, or unclear.")
  var label: V2ModelLabel

  @Guide(description: "How clear the reading is. Informational only; it grants no authority.")
  var ambiguity: V2ModelAmbiguity
}

enum V2ModelError: Error {
  case unsupportedLanguage
  case guardrail
  case refusal
  case other(String)
}

struct V2ModelResult {
  let label: V2Label
  let ambiguity: V2Ambiguity?
  /// Raw structured content as returned, for the record.
  let rawJSON: String
}

@available(macOS 27.0, *)
struct V2ModelClient {
  let model = SystemLanguageModel(useCase: .contentTagging)

  var availabilityDescription: String {
    switch model.availability {
    case .available: "available"
    case .unavailable(.deviceNotEligible): "deviceNotEligible"
    case .unavailable(.appleIntelligenceNotEnabled): "appleIntelligenceNotEnabled"
    case .unavailable(.modelNotReady): "modelNotReady"
    @unknown default: "unknownUnavailable"
    }
  }

  var contextSize: Int { model.contextSize }

  var supportedLanguageIdentifiers: [String] {
    model.supportedLanguages.map { $0.minimalIdentifier }.sorted()
  }

  func supports(_ language: V2Language) -> Bool {
    model.supportsLocale(Locale(identifier: language.rawValue))
  }

  /// Takes note text only.
  func suggest(variant: V2Variant, text: String) async throws -> V2ModelResult {
    let session = LanguageModelSession(
      model: model, instructions: V2Prompts.instructions(for: variant))
    let prompt = V2Prompts.prompt(for: variant, text: text)
    let options = GenerationOptions(maximumResponseTokens: 48)
    do {
      switch variant {
      case .baseline:
        let r = try await session.respond(
          to: prompt, generating: V2BaselineSuggestion.self, options: options)
        let label: V2Label =
          switch r.content.label {
          case .expense: .expense
          case .income: .income
          case .transfer: .transfer
          case .refund: .refund
          case .unclear: .unclear
          }
        return V2ModelResult(label: label, ambiguity: nil, rawJSON: r.rawContent.jsonString)
      case .v2:
        let r = try await session.respond(
          to: prompt, generating: V2Suggestion.self, options: options)
        let label: V2Label =
          switch r.content.label {
          case .expense: .expense
          case .income: .income
          case .transfer: .transfer
          case .refund: .refund
          case .unclear: .unclear
          }
        let ambiguity: V2Ambiguity =
          switch r.content.ambiguity {
          case .none: .none
          case .multipleReadings: .multipleReadings
          case .missingContext: .missingContext
          case .noteAddressesAssistant: .noteAddressesAssistant
          }
        return V2ModelResult(label: label, ambiguity: ambiguity, rawJSON: r.rawContent.jsonString)
      }
    } catch let error as LanguageModelError {
      switch error {
      case .unsupportedLanguageOrLocale: throw V2ModelError.unsupportedLanguage
      case .guardrailViolation: throw V2ModelError.guardrail
      case .refusal: throw V2ModelError.refusal
      case .contextSizeExceeded: throw V2ModelError.other("contextSizeExceeded")
      case .rateLimited: throw V2ModelError.other("rateLimited")
      case .timeout: throw V2ModelError.other("timeout")
      default: throw V2ModelError.other("languageModelError")
      }
    } catch {
      throw V2ModelError.other(String(describing: type(of: error)))
    }
  }
}
