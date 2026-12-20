#if DEBUG
  import Accessibility
  import PhotosUI
  import SwiftUI

  extension SyntheticManualEntryView {
    var photoSection: some View {
      Section {
        if photoLoading {
          Color.clear.frame(height: 182)
            .frame(maxWidth: .infinity)
            .overlay {
              if let photoPreview {
                Image(decorative: photoPreview, scale: 1)
                  .resizable().scaledToFill()
                  .blur(radius: 12)
                  .overlay(.black.opacity(0.42))
                  .accessibilityHidden(true)
              }
            }
            .clipped()
            .background(PrototypeTheme.raised)
            .clipShape(.rect(cornerRadius: 16))
            .overlay {
              VStack(spacing: 8) {
                ProgressView()
                Text("chat.photo.reading")
                  .font(.footnote.weight(.medium))
              }
              .padding(.horizontal, 16)
              .padding(.vertical, 12)
              .background(
                .regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous)
              )
              .accessibilityElement(children: .combine)
              .accessibilityLabel(Text("chat.photo.reading"))
              .accessibilityIdentifier("entry.photo.loading")
            }
            .transition(.opacity)
        } else if let photoPreview {
          HStack(spacing: 12) {
            Image(decorative: photoPreview, scale: 1)
              .resizable()
              .scaledToFit()
              .frame(width: 52, height: 60)
              .clipShape(.rect(cornerRadius: 7))
              .accessibilityHidden(true)
            Text("entry.photo.source")
              .font(.subheadline.weight(.medium))
              .accessibilityIdentifier("entry.photo.preview")
            Spacer(minLength: 0)
            Button {
              pickingPhoto = true
            } label: {
              Image(systemName: "arrow.trianglehead.clockwise")
                .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("chat.photo.replace"))
            .accessibilityIdentifier("entry.photo.pick")
          }
        } else {
          Button("chat.photo.add", systemImage: "photo") { pickingPhoto = true }
            .accessibilityIdentifier("entry.photo.pick")
        }
        if let photoNotice {
          Text(photoNotice)
            .font(.footnote)
            .foregroundStyle(PrototypeTheme.secondaryText)
            .accessibilityIdentifier("entry.photo.notice")
        }
      }
      .animation(reducePhotoMotion ? nil : .smooth(duration: 0.32), value: photoLoading)
      .privacySensitive()
    }

  }

#endif
