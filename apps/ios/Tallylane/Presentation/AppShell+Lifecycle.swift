import SwiftUI
import TallylanePrototype

extension AppShell {
  func handleSelectionChange(from old: AppDestination?, to new: AppDestination?) {
    creating = false
    if new == .chat {
      mainChatPresented = false
      detailChat = nil
    } else if old == .chat {
      startingAutomation = false
    }
    if old != .chat, let old { previousSelection = old }
    if new != .search { searchFocused = false }
    if new != .search && new != .chat {
      searchQuery = ""
      searchPath = []
    }
    if new == .inbox, let id = pendingTriggerInbox {
      detail = .inbox(id)
      pendingTriggerInbox = nil
    } else if new != .chat, old != .chat || new != previousSelection {
      // Leaving Chat for a different destination must not keep the pre-chat detail;
      // closing Chat still returns to the detail it was opened from.
      selectInitialDetail()
    }
  }
}
