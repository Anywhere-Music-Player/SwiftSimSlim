import SwiftUI

struct CreateSimulatorSheet: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  let onCreated: () -> Void

  @State private var catalog: CreationCatalog?
  @State private var modelID = ""
  @State private var runtimeID = ""
  @State private var name = ""
  @State private var maximumSlim = true
  @State private var creating = false
  @State private var error: String?

  private var selected: CreationCatalog.DeviceType? {
    catalog?.models.first { $0.id == modelID }
  }

  private var runtimes: [CreationCatalog.Runtime] {
    catalog?.compatible(with: modelID) ?? []
  }

  private var runtime: CreationCatalog.Runtime? {
    runtimeID.isEmpty ? runtimes.first : runtimes.first { $0.id == runtimeID }
  }

  private var supportsSlim: Bool { ServiceCatalog.supportsPersistence(runtime?.version ?? "") }
  private var deviceName: String {
    name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? (selected?.name ?? "") : name
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Label("Create Simulator", systemImage: "iphone.gen3")
        .font(.title2.bold())
      if let catalog {
        Form {
          Picker("Device", selection: $modelID) {
            ForEach(catalog.models) { device in Text(device.name).tag(device.id) }
          }
          .onChange(of: modelID) { runtimeID = "" }
          Picker("Runtime", selection: $runtimeID) {
            Text("Latest compatible (\(runtimes.first?.name ?? "Unavailable"))").tag("")
            ForEach(runtimes) { runtime in Text(runtime.name).tag(runtime.id) }
          }
          TextField("Name", text: $name, prompt: Text(selected?.name ?? "Simulator name"))
          Toggle(
            "Apply Maximum Slim",
            isOn: Binding(
              get: { supportsSlim && maximumSlim }, set: { maximumSlim = $0 })
          )
          .disabled(!supportsSlim)
        }
        .disabled(creating)
        Text(
          !supportsSlim
            ? "Maximum Slim requires iOS 18.5 or later."
            : maximumSlim
              ? "Disables optional services, including background downloads. UI testing, VoiceOver and accessibility stay enabled. The simulator stays shut down until you boot it for verification."
              : "Creates a new simulator with the standard iOS services and leaves it shut down."
        )
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
      } else if error == nil {
        ProgressView("Loading installed runtimes…")
      }
      if let error {
        Text(error).foregroundStyle(.red).textSelection(.enabled)
          .fixedSize(horizontal: false, vertical: true)
      }
      HStack {
        if creating { ProgressView("Creating simulator…").controlSize(.small) }
        Spacer()
        Button("Cancel", role: .cancel) { dismiss() }
          .keyboardShortcut(.cancelAction).disabled(creating)
        Button("Create") {
          creating = true
          error = nil
          Task {
            do {
              try await model.createSimulator(
                modelID: modelID, runtimeID: runtimeID.isEmpty ? nil : runtimeID,
                name: deviceName, maximumSlim: supportsSlim && maximumSlim)
              onCreated()
              dismiss()
            } catch {
              self.error = error.localizedDescription
              creating = false
            }
          }
        }
        .keyboardShortcut(.defaultAction)
        .disabled(creating || runtime == nil || model.isBusy)
      }
    }
    .padding(24).frame(width: 500)
    .interactiveDismissDisabled(creating)
    .task {
      do {
        let options = try await model.creationCatalog()
        guard let first = options.models.first else {
          throw SimulatorError("Install an iOS Simulator runtime in Xcode to create a device.")
        }
        modelID = first.id
        catalog = options
      } catch { self.error = error.localizedDescription }
    }
  }
}
