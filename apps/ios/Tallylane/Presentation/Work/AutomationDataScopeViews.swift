import SwiftUI
import TallylanePrototype

extension AutomationDataScope {
  /// Shows only the last four digits of an account number.
  func title(locale: Locale) -> String {
    switch self {
    case .allTransactions: locale.appString("automation.scope.all")
    case .bankAccount(let bankCode, let accountNumber):
      "\(bankCode ?? "SePay") ••\(accountNumber.suffix(4))"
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
      guard let number = transaction.accountNumber, !number.isEmpty else { continue }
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
