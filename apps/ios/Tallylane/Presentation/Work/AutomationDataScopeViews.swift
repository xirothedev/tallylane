import SwiftUI
import TallylanePrototype

extension AutomationDataScope {
  /// Masks the account number, keeping enough of it to tell the `others` apart.
  func title(locale: Locale, among others: [AutomationDataScope]) -> String {
    switch self {
    case .allTransactions:
      return locale.appString("automation.scope.all")
    case .bankAccount(let bankCode, _):
      let bank = bankCode ?? locale.appString("automation.scope.unknownBank")
      return "\(bank) \(maskedAccount(among: others) ?? "")"
    }
  }
}

extension SepayAccountModel {
  /// Each bank account seen in the loaded transactions.
  fileprivate var accountScopes: [AutomationDataScope] {
    var accounts: [AutomationDataScope] = []
    for transaction in transactions {
      guard let number = transaction.accountNumber.flatMap(AutomationDataScope.normalizedAccount)
      else { continue }
      let account = AutomationDataScope.bankAccount(
        bankCode: transaction.bankCode, accountNumber: number)
      if !accounts.contains(account) { accounts.append(account) }
    }
    return accounts
  }
}

/// Chooses which real transactions an Automation may read.
struct AutomationDataScopePicker: View {
  @Binding var selection: AutomationDataScope?
  @Environment(SepayAccountModel.self) private var server
  @Environment(\.locale) private var locale

  var body: some View {
    let choices = self.choices
    return VStack(alignment: .leading, spacing: 8) {
      Picker("draft.scope.title", selection: $selection) {
        Text("automation.scope.choose").tag(AutomationDataScope?.none)
        ForEach(choices, id: \.self) { scope in
          Text(verbatim: scope.title(locale: locale, among: choices))
            .tag(AutomationDataScope?.some(scope))
        }
      }
      // The enclosing section or field already shows this title.
      .labelsHidden()
      .pickerStyle(.menu)
      .accessibilityIdentifier("draft.editor.scope")
      if selection != nil { AutomationDataScopeNote() }
    }
    .task { await server.refreshIfNeeded() }
  }

  /// Every transaction, then each bank account seen in the loaded ones.
  private var choices: [AutomationDataScope] {
    var accounts = server.accountScopes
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
  @Environment(SepayAccountModel.self) private var server: SepayAccountModel?
  @Environment(\.locale) private var locale

  var body: some View {
    if let scope = item.automation?.dataScope {
      VStack(alignment: .leading, spacing: 4) {
        Text(verbatim: scope.title(locale: locale, among: server?.accountScopes ?? []))
          .font(.subheadline.weight(.semibold))
        AutomationDataScopeNote()
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityIdentifier("automation.scope.\(item.id)")
      // Other accounts at the same bank decide how much of the number to show.
      .task { await server?.refreshIfNeeded() }
    } else {
      CitationList(sourceIDs: item.sourceIDs, contextID: item.id)
    }
  }
}
