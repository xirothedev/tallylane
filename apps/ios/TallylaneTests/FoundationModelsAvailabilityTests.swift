import FoundationModels
import XCTest

@testable import Tallylane

@available(iOS 26.0, *)
@MainActor
final class FoundationModelsAvailabilityTests: XCTestCase {
  func testSimulatorFoundationModelsAvailabilityAndInference() async {
    let vietnamese = Locale(identifier: "vi_VN")
    let english = Locale(identifier: "en_US")
    let model = SystemLanguageModel.default
    let note =
      "AFM raw available=\(model.isAvailable)"
      + " vi=\(model.supportsLocale(vietnamese)) en=\(model.supportsLocale(english))"
      + " appVi=\(AgentFoundationModels.isAvailable(in: vietnamese))"
      + " intakeVi=\(AutomationIntake.isAvailable(in: vietnamese))"
    XCTContext.runActivity(named: note) { _ in }

    let multi = "Thu thập giao dịch tiền thuê, đối chiếu với tháng trước, rồi tóm tắt chênh lệch."
    let assessment = await AgentFoundationModels.classify(prompt: multi, in: vietnamese)
    XCTAssertTrue(assessment.shouldCreateThread)
    XCTContext.runActivity(
      named: "AFM classify steps=\(assessment.stepCount) thread=\(assessment.shouldCreateThread)"
    ) { _ in }

    do {
      let reply = try await AutomationIntake.review(
        ["Theo dõi tiền thuê mỗi tháng và hỏi tôi trước khi tạo bản nháp."], in: vietnamese)
      switch reply {
      case .question(let text):
        XCTAssertFalse(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        XCTContext.runActivity(named: "AFM intake question length=\(text.count)") { _ in }
      case .draft(let title, let instructions):
        XCTAssertFalse(title.isEmpty)
        XCTAssertFalse(instructions.isEmpty)
        XCTContext.runActivity(named: "AFM intake draft title=\(title.count)") { _ in }
      }
    } catch AutomationIntake.Failure.unavailable {
      XCTContext.runActivity(named: "AFM intake mapped to unavailable") { _ in }
    } catch {
      XCTFail("AFM intake failed with \(error.localizedDescription)")
    }

    let summary = await AgentFoundationModels.summarizeThread(
      prompt: multi, reply: "Tiếp tục trong luồng", in: vietnamese)
    if let summary {
      XCTAssertFalse(summary.isEmpty)
      XCTContext.runActivity(named: "AFM summary length=\(summary.count)") { _ in }
    } else {
      XCTContext.runActivity(named: "AFM summary mapped to unavailable") { _ in }
    }
  }
}
