import SwiftUI

struct SyncStatusView: View {
  var body: some View {
    GeometryReader { geometry in
      ScrollView {
        ContentUnavailableView {
          Label("sync.status.title", systemImage: "arrow.triangle.2.circlepath")
        } description: {
          Text("sync.status.body")
        }
        .frame(maxWidth: .infinity, minHeight: geometry.size.height)
      }
    }
    .accessibilityIdentifier("sync.content")
    .modifier(MainPageStyle(title: "navigation.sync"))
  }
}
