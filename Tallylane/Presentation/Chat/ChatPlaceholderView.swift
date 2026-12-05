import SwiftUI
import TallylanePrototype

// This is a scripted, session-only Chat preview; no model is called.
struct ChatPlaceholderView: View {
  var context: ChatContext = .general
  var onClose: (() -> Void)?
  @Environment(PrototypeStore.self) private var store
  @Environment(\.dismiss) private var dismiss
  @State private var editingText = ""
  private var input: Binding<String> {
    Binding(
      get: { editingText },
      set: {
        editingText = $0
        store.setDraft($0, for: context)
      }
    )
  }
  private var messages: [PrototypeMessage] { store.messages(for: context) }
  @State private var showingHistory = false
  @FocusState private var composing: Bool

  var body: some View {
    NavigationStack {
      ScrollViewReader { proxy in
        ScrollView {
          VStack(alignment: .leading, spacing: 24) {
            if messages.isEmpty {
              VStack(spacing: 18) {
                Image(systemName: "bubble.left.and.bubble.right")
                  .font(.largeTitle)
                  .foregroundStyle(PrototypeTheme.accent)
                  .accessibilityHidden(true)
                Text("chat.empty.title").font(.title2.weight(.semibold))
                Text("chat.empty.message").foregroundStyle(.secondary)
                Button("chat.samplePrompt") {
                  _ = store.send(String(localized: "chat.samplePrompt"), context: context)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("chat.samplePrompt")
              }
              .multilineTextAlignment(.center)
              .frame(maxWidth: .infinity)
              .padding(.vertical, 32)
              .accessibilityIdentifier("chat.empty")
            }
            ForEach(messages) { message in
              switch message.content {
              case .user(let text):
                VStack(alignment: .trailing, spacing: 6) {
                  Text("chat.you").font(.caption).foregroundStyle(.secondary)
                  Text(verbatim: text)
                    .padding(14)
                    .background(PrototypeTheme.raised, in: RoundedRectangle(cornerRadius: 16))
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .id(message.id)
              case .sampleReply:
                VStack(alignment: .leading, spacing: 14) {
                  Text("chat.sampleReply")
                  if context == .general, let draft = store.item("chat-draft") {
                    VStack(alignment: .leading, spacing: 20) {
                      WorkItemTitle(item: draft).font(.headline)
                      DraftSummary(item: draft)
                      CitationList(sourceIDs: draft.sourceIDs, contextID: "chat-draft")
                    }
                    .padding(18)
                    .background(PrototypeTheme.surface, in: RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(PrototypeTheme.separator))
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("chat.draft")
                  }
                }
                .id(message.id)
              }
            }
            if store.scenario == .failure {
              VStack(alignment: .leading, spacing: 12) {
                Label("chat.failed", systemImage: "exclamationmark.triangle")
                Button("action.retry") { store.load(.samples) }
                  .accessibilityIdentifier("chat.retry")
              }
            }
            Color.clear.frame(height: 1).id("chat.bottom")
          }
          .padding(20)
          .frame(maxWidth: 660)
          .frame(maxWidth: .infinity)
        }
        .onChange(of: messages.count) { _, _ in
          if let last = messages.last { proxy.scrollTo(last.id, anchor: .top) }
        }
      }
      .background(PrototypeTheme.canvas)
      .safeAreaInset(edge: .bottom, spacing: 0) { composer }
      .navigationTitle("navigation.chat")
      .navigationBarTitleDisplayMode(.inline)
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("chat.content")
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("action.close", systemImage: "xmark") {
            if let onClose { onClose() } else { dismiss() }
          }
          .keyboardShortcut(.cancelAction)
          .accessibilityIdentifier("chat.close")
        }
        ToolbarItem(placement: .primaryAction) {
          Button("chat.history", systemImage: "clock.arrow.circlepath") { showingHistory = true }
            .accessibilityIdentifier("chat.history")
        }
      }
      .sheet(isPresented: $showingHistory) {
        history
          .presentationSizing(.form)
      }
      .onAppear { editingText = store.draft(for: context) }
      .onChange(of: context) { _, newContext in
        editingText = store.draft(for: newContext)
      }
    }
  }

  private var composer: some View {
    HStack(alignment: .bottom, spacing: 12) {
      TextField("chat.prompt", text: input, axis: .vertical)
        .lineLimit(1...4)
        .focused($composing)
        .submitLabel(.send)
        .onSubmit(send)
        .accessibilityIdentifier("chat.composer")
      Button("chat.send", systemImage: "arrow.up") { send() }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderedProminent)
        .disabled(input.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        .accessibilityIdentifier("chat.send")
    }
    .padding(16)
    .background(PrototypeTheme.surface)
    .overlay(alignment: .top) { Divider() }
  }

  private var history: some View {
    NavigationStack {
      List {
        Text("chat.history.notice").font(.caption).foregroundStyle(.secondary)
        ForEach(messages) { message in
          switch message.content {
          case .user(let text): Text(verbatim: text)
          case .sampleReply: Text("chat.sampleReply")
          }
        }
        if messages.isEmpty { Text("chat.history.empty") }
        Button("chat.new", systemImage: "square.and.pencil") {
          store.newConversation(context: context)
          editingText = ""
          showingHistory = false
        }
        .accessibilityIdentifier("chat.new")
      }
      .navigationTitle("chat.history")
      .navigationBarTitleDisplayMode(.inline)
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("chat.history.content")
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("action.close") { showingHistory = false }
            .accessibilityIdentifier("chat.history.close")
        }
      }
    }
  }

  private func send() {
    if store.send(input.wrappedValue, context: context) {
      input.wrappedValue = ""
      composing = false
    }
  }
}
