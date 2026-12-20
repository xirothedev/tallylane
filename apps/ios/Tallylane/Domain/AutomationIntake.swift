import Foundation
import FoundationModels

enum AutomationIntake {
  enum Reply {
    case question(String)
    case draft(title: String, instructions: String)
  }

  struct Revision {
    let title: String
    let instructions: String
  }

  enum Failure: Error {
    case unavailable
  }

  nonisolated static func isAvailable(in locale: Locale) -> Bool {
    #if DEBUG
      if ProcessInfo.processInfo.arguments.contains("-prototype-automation-model-unavailable") {
        return false
      }
    #endif
    guard #available(iOS 26.0, *) else { return false }
    let model = SystemLanguageModel.default
    return model.isAvailable && model.supportsLocale(locale)
  }

  static func review(_ answers: [String], in locale: Locale) async throws -> Reply {
    guard #available(iOS 26.0, *), isAvailable(in: locale) else { throw Failure.unavailable }
    let session = LanguageModelSession(
      instructions: """
        Interview the speaker about an Automation to help them review their recorded finances.
        Answer using the speaker's language. Ask one useful question if the goal or trigger is \
        unclear.
        When someone asks to watch spending but gives no specific focus or timing, ask which
        spending to review and how often. Carry forward their prior answers from the interview.
        If the goal is clear, propose a short title and instructions faithfully using their words.
        Keep any named spending category, date, weekday or frequency consistent with their request.
        The user sets dates, data access and actions in a separate review. Never invent dates, \
        amounts,
        access, or actions. Never imply that anything is approved, scheduled, or executing.
        """)
    do {
      switch try await session.respond(
        to: answers.joined(separator: "\n"), generating: ModelReply.self
      ).content {
      case .question(let text): return .question(text)
      case .draft(let title, let instructions):
        return .draft(title: title, instructions: instructions)
      }
    } catch  where unsupportedLocale(error) {
      throw Failure.unavailable
    }
  }

  static func revise(
    title: String, instructions: String, request: String, in locale: Locale
  ) async throws -> Revision {
    guard #available(iOS 26.0, *), isAvailable(in: locale) else { throw Failure.unavailable }
    let session = LanguageModelSession(
      instructions: """
        Revise the title and instructions of a financial Automation draft on the device.
        Apply the requested text changes and keep any details the speaker did not change.
        Use the speaker's language. Keep the title short. Do not claim approval, activation,
        or a change to configured sources, actions or schedule. Those are fields the user edits.
        """)
    do {
      let revision = try await session.respond(
        to: """
          Current title: \(title)
          Current instructions: \(instructions)
          Requested revision: \(request)
          """,
        generating: ModelRevision.self
      ).content
      return Revision(title: revision.title, instructions: revision.instructions)
    } catch  where unsupportedLocale(error) {
      throw Failure.unavailable
    }
  }

  @available(iOS 26.0, *)
  private static func unsupportedLocale(_ error: any Error) -> Bool {
    if #available(iOS 27.0, *) {
      guard let error = error as? LanguageModelError else { return false }
      if case .unsupportedLanguageOrLocale = error { return true }
    } else if let error = error as? LanguageModelSession.GenerationError,
      case .unsupportedLanguageOrLocale = error
    {
      return true
    }
    return false
  }

  @available(iOS 26.0, *)
  @Generable
  fileprivate enum ModelReply {
    case question(String)
    case draft(title: String, instructions: String)
  }

  @available(iOS 26.0, *)
  @Generable
  fileprivate struct ModelRevision {
    let title: String
    let instructions: String
  }
}
