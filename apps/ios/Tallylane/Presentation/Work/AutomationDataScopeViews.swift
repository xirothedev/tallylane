import SwiftUI
import TallylanePrototype

extension AutomationDataScope {
  /// The server's rule, so one account written two ways stays one choice.
  nonisolated static func normalizedAccount(_ number: String) -> String? {
    let digits = number.filter { $0.isASCII && $0.isNumber }
    if digits.count >= 4 { return digits }
    let token = number.folding(options: .diacriticInsensitive, locale: nil).uppercased()
      .split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
      .joined(separator: "_")
    return token.isEmpty ? nil : token
  }

  /// Shows only the last four digits of an account number.
  func title(locale: Locale) -> String {
    switch self {
    case .allTransactions: locale.appString("automation.scope.all")
    case .bankAccount(let bankCode, let accountNumber):
      "\(bankCode ?? locale.appString("automation.scope.unknownBank")) ••\(accountNumber.suffix(4))"
    }
  }
}

/// Chooses which real transactions an Automation may read.
struct AutomationDataScopePicker: View {
  @Binding var selection: AutomationDataScope?
  @Environment(SepayAccountModel.self) private var server
  @Environment(\.locale) private var locale

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Picker("draft.scope.title", selection: $selection) {
        Text("automation.scope.choose").tag(AutomationDataScope?.none)
        ForEach(choices, id: \.self) { scope in
          Text(verbatim: scope.title(locale: locale)).tag(AutomationDataScope?.some(scope))
        }
      }
      .pickerStyle(.menu)
      .accessibilityIdentifier("draft.editor.scope")
      if selection != nil { AutomationDataScopeNote() }
    }
    .task { await server.refreshIfNeeded() }
  }

  /// Every transaction, then each bank account seen in the loaded ones.
  private var choices: [AutomationDataScope] {
    var accounts: [AutomationDataScope] = []
    for transaction in server.transactions {
      guard let number = transaction.accountNumber.flatMap(AutomationDataScope.normalizedAccount)
      else { continue }
      let account = AutomationDataScope.bankAccount(
        bankCode: transaction.bankCode, accountNumber: number)
      if !accounts.contains(account) { accounts.append(account) }
    }
    // A saved account stays selectable while its transactions are not loaded.
    if let selection, selection != .allTransactions, !accounts.contains(selection) {
      accounts.append(selection)
    }
    return [.allTransactions] + accounts
  }
}

private struct AutomationDataScopeNote: View {
  var body: some View {
    Text("automation.scope.note")
      .font(.footnote)
      .foregroundStyle(PrototypeTheme.secondaryText)
  }
}

/// What an item reads: its data scope in plain sight, otherwise its source references.
struct AutomationSources: View {
  let item: PrototypeWorkItem
  @Environment(\.locale) private var locale

  var body: some View {
    if let scope = item.automation?.dataScope {
      VStack(alignment: .leading, spacing: 4) {
        Text(verbatim: scope.title(locale: locale))
          .font(.subheadline.weight(.semibold))
        AutomationDataScopeNote()
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityIdentifier("automation.scope.\(item.id)")
    } else {
      CitationList(sourceIDs: item.sourceIDs, contextID: item.id)
    }
  }
}
