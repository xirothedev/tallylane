import SwiftUI
import TallylanePrototype

extension PrototypeInboxItem.Kind {
  var symbol: String {
    switch self {
    case .draft: "bolt"
    case .finding: "chart.line.uptrend.xyaxis"
    case .review: "exclamationmark.circle"
    case .result: "checkmark.seal"
    case .task: "checkmark.circle"
    }
  }

  var detailLabel: LocalizedStringKey {
    switch self {
    case .draft: "work.section.automations"
    case .finding: "inbox.kind.finding"
    case .review: "inbox.review.label"
    case .result: "inbox.kind.result"
    case .task: "inbox.task.label"
    }
  }
}
