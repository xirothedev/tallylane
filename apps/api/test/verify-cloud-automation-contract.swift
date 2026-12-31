import Foundation

struct CloudAutomationContract: Decodable {
  struct Provider: Decodable, Equatable {
    let name: String
    let host: String
  }

  struct Consent: Decodable {
    let provider: Provider
    let approved: Bool
  }

  struct Input: Decodable {
    let operation: String
    let locale: String
    let answers: [String]?
    let title: String?
    let instructions: String?
    let request: String?
  }

  struct Request: Decodable {
    let input: Input
    let consent: Consent
  }

  struct Reply: Decodable {
    let kind: String
    let question: String?
    let title: String?
    let instructions: String?
  }

  struct Event: Decodable {
    let type: String
    let reply: Reply?
    let code: String?
  }

  struct Events: Decodable {
    let partial: Event
    let finalDraft: Event
    let finalQuestion: Event
    let error: Event
  }

  let consent: Consent
  let draftRequest: Request
  let revisionRequest: Request
  let events: Events
}

let fixture = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
let contract = try JSONDecoder().decode(CloudAutomationContract.self, from: fixture)

precondition(contract.consent.provider.host == "llm.example.com")
precondition(contract.consent.provider.name == "Example AI")
precondition(contract.consent.approved)
precondition(contract.draftRequest.input.operation == "draft")
precondition(contract.draftRequest.input.locale == "vi-VN")
precondition(contract.draftRequest.input.answers?.count == 1)
precondition(contract.draftRequest.consent.provider == contract.consent.provider)
precondition(contract.draftRequest.consent.approved == contract.consent.approved)
precondition(contract.revisionRequest.input.operation == "revise")
precondition(contract.revisionRequest.consent.provider == contract.consent.provider)
precondition(contract.revisionRequest.input.title != nil)
precondition(contract.revisionRequest.input.instructions != nil)
precondition(contract.revisionRequest.input.request != nil)

precondition(contract.events.partial.type == "partial")
precondition(contract.events.partial.reply?.kind == "draft")
precondition(contract.events.partial.reply?.title != nil)
precondition(contract.events.partial.reply?.instructions == nil)

precondition(contract.events.finalDraft.type == "final")
precondition(contract.events.finalDraft.reply?.kind == "draft")
precondition(contract.events.finalDraft.reply?.title != nil)
precondition(contract.events.finalDraft.reply?.instructions != nil)

precondition(contract.events.finalQuestion.type == "final")
precondition(contract.events.finalQuestion.reply?.kind == "question")
precondition(contract.events.finalQuestion.reply?.question != nil)

precondition(contract.events.error.type == "error")
precondition(contract.events.error.code == "UNAVAILABLE")
print("Swift decoded the v1 Cloud Automation request and stream fixtures.")
