import SwiftUI
import TallylanePrototype

extension TaskEditor {
  var projectPicker: some View {
    Menu {
      Picker("task.project", selection: $properties.projectID) {
        Text("project.none").tag(nil as UUID?)
        ForEach(store.projects) { project in
          ProjectLabel(project: project).tag(Optional(project.id))
        }
      }
      .sensoryFeedback(.selection, trigger: properties.projectID)
      Button("project.create", systemImage: "plus") { creatingProject = true }
    } label: {
      LabeledContent("task.project") {
        if let project = store.project(properties.projectID) {
          ProjectLabel(project: project)
        } else {
          Text("project.none")
        }
      }
    }
  }

  var unusedLabels: [String] {
    store.taskLabels.filter { label in
      !properties.labels.contains { $0.localizedCaseInsensitiveCompare(label) == .orderedSame }
    }
  }

  func validNewLabel(_ input: String) -> Bool {
    let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
    return (1...40).contains(name.count) && properties.labels.count < 20
      && !properties.labels.contains { $0.localizedCaseInsensitiveCompare(name) == .orderedSame }
  }

  func addLabel(_ input: String) {
    guard validNewLabel(input) else { return }
    properties.labels.append(input.trimmingCharacters(in: .whitespacesAndNewlines))
    labelInput = ""
  }
}
