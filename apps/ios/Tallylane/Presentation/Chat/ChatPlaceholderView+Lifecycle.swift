import Accessibility
import PhotosUI
import SwiftUI
import TallylanePrototype

#if canImport(UIKit)
  import UIKit
#endif

extension ChatPlaceholderView {
  func conversationChrome() -> some View {
    conversationSheets
      .interactiveDismissDisabled(composerHasMarkedText || pendingClose)
      .onAppear(perform: handleChatAppear)
      .onDisappear(perform: handleChatDisappear)
      .onChange(of: context) { _, newContext in
        handleContextChange(newContext)
      }
      .onChange(of: composerHasMarkedText) { _, isMarked in
        handleMarkedTextChange(isMarked)
      }
      .onChange(of: scenePhase) { _, phase in
        if phase == .active, automationID == nil { _ = store.visitMainChat() }
      }
      .onChange(of: questionFlow != nil) { _, isAsking in
        if isAsking {
          composing = false
          composerResetToken = UUID()
          showsAttachmentPicker = false
        }
      }
      #if DEBUG
        .overlay(alignment: .bottomLeading) {
          draftTimelineDebug
        }
      #endif
  }

  func handleChatAppear() {
    activeContext = context
    if let openThreadID {
      editingText = store.agentThreadDraft(id: openThreadID)
    } else if let automationID {
      editingText = store.automationDraft(id: automationID)
    } else {
      editingText = store.draft(for: activeContext)
      if !embedded { _ = store.visitMainChat() }
      if startAutomation { beginAutomation() }
    }
    if let automationID {
      store.proposeAutomationAttachment(.work(automationID), id: automationID)
    } else if context != .general {
      store.proposeChatAttachment(context)
    }
    if focusOnOpen {
      DispatchQueue.main.async { panelFocused = true }
    }
    #if DEBUG
      store.recordDraftEvent(
        "onAppear", context: String(describing: activeContext), value: editingText)
    #endif
  }

  func handleChatDisappear() {
    #if DEBUG
      store.recordDraftEvent(
        "onDisappear", context: String(describing: activeContext), value: editingText)
    #endif
  }

  func handleContextChange(_ newContext: ChatContext) {
    if composerHasMarkedText {
      pendingContextSwitch = newContext
      deferredNotice = locale.appString("chat.composition.pendingContextSwitch")
    } else {
      applyContextSwitch(to: newContext)
      if focusOnOpen {
        DispatchQueue.main.async { panelFocused = true }
      }
    }
  }

  func handleMarkedTextChange(_ isMarked: Bool) {
    guard !isMarked else { return }
    if pendingClose {
      pendingClose = false
      deferredNotice = nil
      if let onClose { onClose() } else { dismiss() }
      return
    }
    if let pending = pendingContextSwitch {
      pendingContextSwitch = nil
      deferredNotice = nil
      applyContextSwitch(to: pending)
    } else {
      deferredNotice = nil
    }
    if automationID == nil { _ = store.visitMainChat() }
  }

  #if DEBUG
    @ViewBuilder var draftTimelineDebug: some View {
      if store.showsDraftTimelineDebug {
        Text(
          store.draftTimeline.map {
            "\($0.order):\($0.name)[\($0.context)]len=\($0.valueLength):\($0.value)"
          }.joined(separator: "\n")
        )
        .font(.system(size: 8))
        .opacity(0.01)
        .accessibilityIdentifier("debug.draftTimeline")
        .accessibilityLabel(
          Text(
            store.draftTimeline.map {
              "\($0.order):\($0.name)[\($0.context)]len=\($0.valueLength):\($0.value)"
            }.joined(separator: "|")))
      }
    }
  #endif

  var conversationSheets: some View {
    conversationNavigation
      .photosPicker(isPresented: $selectingPhoto, selection: $selectedPhoto, matching: .images)
      .fileImporter(isPresented: $selectingFile, allowedContentTypes: [.data]) { result in
        attachChatFile(result)
      }
      .sheet(isPresented: $showsConnectors) {
        ConnectorLibraryView(mode: .connectors) { name, available in
          recordConnector(name, available: available)
        }
      }
      .sheet(isPresented: $showsSkills) {
        ConnectorLibraryView(mode: .skills, onSelectSkill: recordSkill)
      }
      .alert("chat.file.failed", isPresented: $fileFailure) {
        Button("action.done", role: .cancel) {}
      }
      .task(id: selectedPhoto) { await loadPhoto() }
      .task(id: scanID) { await readPhoto() }
      .alert(LocalizedStringKey(photoSaveFailureKey), isPresented: $photoSaveFailed) {
        Button("action.done", role: .cancel) {}
      }
      .task(id: automationRequest) {
        if let automationRequest { await reviewAutomation(automationRequest) }
      }
      .sheet(item: $manualAutomation) { draft in
        AutomationTextEditor(title: draft.title, instructions: draft.instructions) {
          saveManualAutomation(draft, title: $0, instructions: $1)
        }
      }
      .sheet(isPresented: $showsThreadList) { threadListSheet }
      .sheet(item: $cloudAutomation) { sheet in
        AutomationCloudIntakeSheet(
          input: sheet.input,
          revisionID: sheet.revisionID,
          onQuestion: { acceptCloudQuestion($0, instruction: sheet.instruction) },
          onDraft: {
            acceptCloudDraft($0, instructions: $1, revisionID: $2, instruction: sheet.instruction)
          }
        )
      }
      .confirmationDialog(
        "automation.delete.confirm", isPresented: $confirmingDelete, titleVisibility: .visible
      ) {
        Button("automation.delete.action", role: .destructive) {
          guard let automationID, store.deleteAutomation(id: automationID) else {
            PrototypeHaptics.error()
            return
          }
          PrototypeHaptics.warning()
          if let onClose { onClose() } else { dismiss() }
        }
        Button("action.cancel", role: .cancel) {}
      } message: {
        Text("automation.delete.body")
      }
  }

  var conversationNavigation: some View {
    conversationScroll
      .navigationTitle(
        LocalizedStringKey(automationID == nil ? "navigation.chat" : "chat.automation.title")
      )
      .navigationBarTitleDisplayMode(.inline)
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("chat.content")
      .sheet(
        isPresented: Binding(
          get: { boundRoute != nil },
          set: { if !$0 { boundRoute = nil } })
      ) {
        if let boundRoute {
          NavigationStack {
            boundDestination(boundRoute)
              .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                  Button("action.close") { self.boundRoute = nil }
                }
              }
          }
        }
      }
      .toolbar {
        if automationID != nil {
          ToolbarItem(placement: .topBarTrailing) {
            Menu {
              Button(role: .destructive) {
                confirmingDelete = true
              } label: {
                Label("automation.delete", systemImage: "trash")
              }
            } label: {
              Image(systemName: "ellipsis")
                .font(.system(size: 16, weight: .semibold))
                .accessibilityLabel(Text("automation.menu"))
            }
            .accessibilityIdentifier("chat.automation.menu")
          }
        }
        ToolbarItem(placement: .cancellationAction) {
          Button("action.close", systemImage: "xmark", action: close)
            .keyboardShortcut(.cancelAction)
            .accessibilityIdentifier("chat.close")
        }
      }
      .accessibilityAction(.escape, close)
  }
}
