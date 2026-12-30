import SwiftUI

struct ServerLoadingRow: View {
  var body: some View {
    HStack(spacing: 8) {
      ProgressView()
      Text("server.loading")
        .foregroundStyle(.secondary)
    }
  }
}

struct ServerErrorBanner: View {
  let messageKey: String

  var body: some View {
    Label {
      Text(LocalizedStringKey(messageKey))
    } icon: {
      Image(systemName: "exclamationmark.triangle")
    }
    .font(.footnote)
    .foregroundStyle(.orange)
  }
}

struct ServerCachedBanner: View {
  let title: LocalizedStringKey

  var body: some View {
    Label(title, systemImage: "wifi.slash")
      .font(.footnote)
      .foregroundStyle(.secondary)
  }
}
