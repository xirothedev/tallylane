import Foundation
import FoundationModels

enum AutomationIntake {
  @Generable
  enum Reply {
    case question(String)
    case draft(title: String, instructions: String)
  }

  @Generable
  struct Revision {
    let title: String
    let instructions: String
  }

  enum Failure: Error {
    case unavailable
  }

  nonisolated static func isAvailable(in locale: Locale) -> Bool {
    let model = SystemLanguageModel.default
    return model.isAvailable && model.supportsLocale(locale)
  }

  static func review(_ answers: [String], in locale: Locale) async throws -> Reply {
    guard isAvailable(in: locale) else { throw Failure.unavailable }
    let session = LanguageModelSession(
      instructions: """
        Interview the speaker about an Automation to help them review their recorded finances.
        Answer using the speaker's language. Ask one useful question if the goal or trigger is unclear.
        When someone asks to watch spending but gives no specific focus or timing, ask which
        spending to review and how often. Carry forward their prior answers from the interview.
        If the goal is clear, propose a short title and instructions faithfully using their words.
        Keep any named spending category, date, weekday or frequency consistent with their request.
        The user sets dates, data access and actions in a separate review. Never invent dates, amounts,
        access, or actions. Never imply that anything is approved, scheduled, or executing.
        """)
    do {
      return try await session.respond(
        to: answers.joined(separator: "\n"), generating: Reply.self
      ).content
    } catch LanguageModelError.unsupportedLanguageOrLocale {
      throw Failure.unavailable
    }
  }

  static func revise(
    title: String, instructions: String, request: String, in locale: Locale
  ) async throws -> Revision {
    guard isAvailable(in: locale) else { throw Failure.unavailable }
    let session = LanguageModelSession(
      instructions: """
        Revise the title and instructions of a financial Automation draft on the device.
        Apply the requested text changes and keep any details the speaker did not change.
        Use the speaker's language. Keep the title short. Do not claim approval, activation,
        or a change to configured sources, actions or schedule. Those are fields the user edits.
        """)
    do {
      return try await session.respond(
        to: """
          Current title: \(title)
          Current instructions: \(instructions)
          Requested revision: \(request)
          """,
        generating: Revision.self
      ).content
    } catch LanguageModelError.unsupportedLanguageOrLocale {
      throw Failure.unavailable
    }
  }
}
