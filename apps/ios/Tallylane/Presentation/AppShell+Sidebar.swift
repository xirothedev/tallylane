import SwiftUI
import TallylanePrototype
import UIKit

extension AppShell {
  var sidebar: some View {
    let pinsSearchAndSettings = UIDevice.current.userInterfaceIdiom == .pad
    return List(selection: Binding(get: { selection }, set: { selectDestination($0) })) {
      Section {
        ForEach([AppDestination.overview, .transactions, .inbox, .work, .documents, .chat]) {
          sidebarLink($0)
        }
      }
      if !pinsSearchAndSettings {
        Section {
          sidebarLink(.settings)
          sidebarLink(.search)
        }
      }
    }
    .safeAreaInset(edge: .bottom, spacing: 0) {
      if pinsSearchAndSettings {
        VStack(spacing: 2) {
          sidebarFooterButton(.search)
          sidebarFooterButton(.settings)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(PrototypeTheme.raised)
      }
    }
    .navigationTitle("app.name")
    .toolbarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        sidebarCreateMenu
      }
    }
    .navigationSplitViewColumnWidth(
      min: dynamicTypeSize.isAccessibilitySize ? 250 : 160,
      ideal: dynamicTypeSize.isAccessibilitySize ? 280 : 190,
      max: dynamicTypeSize.isAccessibilitySize ? 320 : 230
    )
    .tint(PrototypeTheme.sidebarSelection)
    .scrollContentBackground(.hidden)
    .background(PrototypeTheme.raised)
  }

  var sidebarCreateMenu: some View {
    Menu {
      if let createTransaction {
        Button("dock.transaction", systemImage: "square.and.pencil") {
          PrototypeHaptics.impact()
          createTransaction()
        }
      }
      if let importTransaction {
        Button("dock.transaction.photo", systemImage: "photo") {
          PrototypeHaptics.impact()
          importTransaction()
        }
      }
      Button("dock.task.create", systemImage: "checkmark.circle") {
        PrototypeHaptics.impact()
        creatingTask = true
      }
      Button("document.create", systemImage: "doc.badge.plus") {
        PrototypeHaptics.impact()
        choosingDocumentLocation = true
      }
      Button("automation.create", systemImage: "bolt.badge.clock") {
        startingAutomation = true
        selectDestination(.chat)
      }
      .accessibilityIdentifier("dock.automation.create")
    } label: {
      PrototypeGlyph(symbol: "plus", weight: .bold)
        .frame(width: 16, height: 16)
        .accessibilityLabel(Text("dock.add"))
    }
    .accessibilityIdentifier("dock.add")
  }

  func sidebarLink(_ destination: AppDestination) -> some View {
    NavigationLink(value: destination) {
      if dynamicTypeSize.isAccessibilitySize {
        sidebarLabel(destination)
      } else {
        Label(destination.title, systemImage: destination.symbol)
          .listItemTint(PrototypeTheme.sidebarIcon)
      }
    }
    .accessibilityIdentifier(destination.accessibilityID)
  }

  func sidebarFooterButton(_ destination: AppDestination) -> some View {
    let selected = selection == destination
    return Button {
      selectDestination(destination)
    } label: {
      sidebarLabel(destination)
        .foregroundStyle(selected ? .white : .primary)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .background(
          selected ? PrototypeTheme.sidebarSelection : .clear, in: .rect(cornerRadius: 12)
        )
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(selected ? .isSelected : [])
    .accessibilityIdentifier(destination.accessibilityID)
  }

  @ViewBuilder func sidebarLabel(_ destination: AppDestination) -> some View {
    let icon = PrototypeGlyph(
      symbol: destination.symbol, weight: selection == destination ? .fill : .regular
    )
    .frame(width: 18, height: 18)
    .foregroundStyle(selection == destination ? .white : PrototypeTheme.sidebarIcon)
    .accessibilityHidden(true)
    if dynamicTypeSize.isAccessibilitySize {
      VStack(alignment: .leading, spacing: 4) {
        icon
        Text(destination.title)
          .foregroundStyle(selection == destination ? .white : .primary)
          .fixedSize(horizontal: false, vertical: true)
      }
    } else {
      Label {
        Text(destination.title)
      } icon: {
        icon
      }
    }
  }
}
