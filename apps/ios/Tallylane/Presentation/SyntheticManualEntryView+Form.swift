#if DEBUG
  import Accessibility
  import PhotosUI
  import SwiftUI

  extension SyntheticManualEntryView {
    var amountSection: some View {
      Section {
        VStack(alignment: .leading, spacing: 4) {
          AmountRowLayout(stack: dynamicTypeSize.isAccessibilitySize) {
            HStack(spacing: 3) {
              Text("entry.amount.section")
              Text("*").foregroundStyle(requiredMarkerColor).accessibilityHidden(true)
            }
            TextField("entry.amount.label", text: $draft.amountText)
              .keyboardType(.numbersAndPunctuation)
              .submitLabel(.done)
              .focused($amountFocused)
              .onSubmit { amountFocused = false }
              .autocorrectionDisabled()
              .multilineTextAlignment(.trailing)
              .frame(maxWidth: .infinity, minHeight: 44, alignment: .trailing)
              .contentShape(Rectangle())
              .accessibilityLabel(Text("entry.amount.required"))
              .accessibilityIdentifier("entry.amount")
            (draft.amountText.isEmpty
              ? Text("entry.amount.label") : Text(verbatim: draft.amountText))
              .fixedSize()
              .hidden()
              .accessibilityHidden(true)
          }
          if !draft.amountText.isEmpty {
            ViewThatFits(in: .horizontal) {
              Text(verbatim: draft.amountText)
                .fixedSize()
                .hidden()
                .frame(height: 0)
              VStack(alignment: .leading, spacing: 2) {
                Text("entry.amount.fullValue").font(.caption).foregroundStyle(.secondary)
                Text(verbatim: draft.amountText).fixedSize(horizontal: false, vertical: true)
              }
            }
            .accessibilityHidden(true)
          }
        }
        Picker("entry.currency", selection: $draft.currency) {
          Text("VND").tag("VND")
          Text("USD").tag("USD")
        }.accessibilityIdentifier("entry.currency")
        if let error {
          Label(LocalizedStringKey(errorKey(error)), systemImage: "exclamationmark.circle")
            .foregroundStyle(.red)
            .accessibilityIdentifier("entry.amount.error")
        }
      }
    }

    var choicesSection: some View {
      Section {
        Menu {
          ForEach(SyntheticManualEntry.Direction.allCases, id: \.self) { value in
            Button {
              draft.selectDirection(value)
            } label: {
              Text(LocalizedStringKey("entry.direction." + value.rawValue))
            }
            .accessibilityAddTraits(draft.direction == value ? .isSelected : [])
            .accessibilityIdentifier("entry.direction.choice.\(value.rawValue)")
          }
        } label: {
          choiceLabel("entry.direction", value: "entry.direction." + draft.direction.rawValue)
        }
        .tint(.primary)
        .accessibilityIdentifier("entry.direction")
        .accessibilityValue(
          Text(
            draft.directionConfirmed
              ? "entry.status.selected"
              : (draft.direction == .unresolved
                ? "entry.status.unreviewed" : "entry.status.suggested")))

        Group {
          if dynamicTypeSize.isAccessibilitySize {
            Button {
              choosingMeaning = true
            } label: {
              choiceLabel("entry.meaning", value: "entry.meaning." + draft.meaning.rawValue)
            }
            .buttonStyle(.plain)
          } else {
            Menu {
              meaningOptions
            } label: {
              choiceLabel("entry.meaning", value: "entry.meaning." + draft.meaning.rawValue)
            }
          }
        }
        .tint(.primary)
        .accessibilityIdentifier("entry.meaning")
        .accessibilityValue(
          Text(
            draft.meaningConfirmed
              ? "entry.status.selected"
              : (draft.meaning == .unresolved
                ? "entry.status.unreviewed" : "entry.status.suggested")))
      }
    }

    var meaningOptions: some View {
      ForEach(SyntheticManualEntry.Meaning.allCases, id: \.self) { value in
        Button {
          draft.selectMeaning(value)
          choosingMeaning = false
        } label: {
          Text(LocalizedStringKey("entry.meaning." + value.rawValue))
        }
        .accessibilityAddTraits(draft.meaning == value ? .isSelected : [])
        .accessibilityIdentifier("entry.meaning.choice.\(value.rawValue)")
      }
    }

    func choiceLabel(_ title: LocalizedStringKey, value: String) -> some View {
      ViewThatFits(in: .horizontal) {
        HStack {
          Text(title).foregroundStyle(.primary)
          Spacer(minLength: 8)
          choiceValue(value)
        }
        VStack(alignment: .leading, spacing: 6) {
          Text(title).foregroundStyle(.primary)
          choiceValue(value)
        }
      }
    }

    func choiceValue(_ value: String) -> some View {
      HStack(spacing: 6) {
        Text(LocalizedStringKey(value)).foregroundStyle(.primary)
        Image(systemName: "chevron.up.chevron.down").font(.caption).foregroundStyle(.secondary)
          .accessibilityHidden(true)
      }
    }

    var detailsSection: some View {
      Section {
        TextField("entry.category.placeholder", text: $draft.category)
          .focused($detailFocus, equals: .category)
          .accessibilityLabel(Text("entry.category.section"))
          .accessibilityIdentifier("entry.category")
        TextField("entry.note", text: $draft.note, axis: .vertical)
          .focused($detailFocus, equals: .note)
          .accessibilityLabel(Text("entry.note"))
          .accessibilityIdentifier("entry.note")
        Button {
          editingDate = true
        } label: {
          ViewThatFits(in: .horizontal) {
            HStack {
              Text("entry.date")
              Spacer(minLength: 8)
              dateValue
            }
            VStack(alignment: .leading, spacing: 4) {
              Text("entry.date")
              dateValue
            }
          }
          .foregroundStyle(.primary)
        }
        .accessibilityIdentifier("entry.date.edit")
        DisclosureGroup(isExpanded: $contextExpanded) {
          TextField("entry.account", text: $draft.account)
            .focused($detailFocus, equals: .account)
            .accessibilityLabel(Text("entry.account"))
            .accessibilityIdentifier("entry.account")
          TextField("entry.source", text: $draft.source)
            .focused($detailFocus, equals: .source)
            .accessibilityLabel(Text("entry.source"))
            .accessibilityIdentifier("entry.source")
          Text("entry.context.help").font(.footnote).foregroundStyle(.secondary)
        } label: {
          Text("entry.context.section")
            .accessibilityIdentifier("entry.context.disclosure")
        }
      }
    }

    var dateValue: some View {
      Text(verbatim: draft.dateText(locale: locale))
        .foregroundStyle(.primary)
    }

    var requiredMarkerColor: Color {
      colorScheme == .dark ? .red : Color(red: 0.7, green: 0.1, blue: 0.08)
    }

    var draftStatusSection: some View {
      Section {
        if saved {
          Label("entry.saved", systemImage: "checkmark.circle")
            .accessibilityIdentifier("entry.saved")
        }
        if savedDraft {
          Label(
            store.isDurable ? "entry.draft.savedOnDevice" : "entry.draft.saved",
            systemImage: "tray.and.arrow.down"
          )
          .accessibilityIdentifier("entry.draft.saved")
        }
        if currentDraftID != nil {
          Text(store.isDurable ? "entry.draft.editingOnDevice" : "entry.draft.editing")
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
      }
    }

    var actionSection: some View {
      Section {
        if previewStale {
          Label("entry.preview.stale", systemImage: "exclamationmark.circle")
            .foregroundStyle(.red)
            .accessibilityFocused($errorFocus, equals: .previewStale)
        }
        if let error {
          Label(LocalizedStringKey(errorKey(error)), systemImage: "exclamationmark.circle")
            .foregroundStyle(.red)
            .accessibilityFocused($errorFocus, equals: .validationError)
            .accessibilityIdentifier("entry.preview.error")
        }
        if let duplicateStaleMessage {
          Label(duplicateStaleMessage, systemImage: "exclamationmark.circle")
            .foregroundStyle(.red)
            .accessibilityFocused($errorFocus, equals: .duplicateStale)
            .accessibilityIdentifier("entry.duplicate.staleMessage")
        }
        if completionNeedsReview {
          Label("entry.preview.incomplete", systemImage: "exclamationmark.circle")
            .foregroundStyle(.red)
            .accessibilityFocused($errorFocus, equals: .incomplete)
            .accessibilityIdentifier("entry.preview.incomplete")
        }
        if let id = currentDraftID, let record = store.draft(id: id) {
          Button("transaction.draft.delete", systemImage: "trash", role: .destructive) {
            deletingDraft = record
          }
          .accessibilityIdentifier("entry.draft.delete")
        }
      }
      .onChange(of: error) { _, newError in
        if let newError {
          announceValidationError(
            locale.appString(String.LocalizationValue(errorKey(newError))), focus: .validationError)
        }
      }
      .onChange(of: completionNeedsReview) { _, needsReview in
        if needsReview {
          announceValidationError(
            locale.appString("entry.preview.incomplete"), focus: .incomplete)
        }
      }
      .onChange(of: previewStale) { _, stale in
        if stale {
          announceValidationError(
            locale.appString("entry.preview.stale"), focus: .previewStale)
        }
      }
      .onChange(of: duplicateStaleMessage) { _, message in
        if let message {
          announceValidationError(message, focus: .duplicateStale)
        }
      }
    }

  }

#endif
