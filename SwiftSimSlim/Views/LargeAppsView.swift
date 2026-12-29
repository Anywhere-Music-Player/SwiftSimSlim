import SwiftUI

struct LargeAppsView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  let devices: [SimulatorDevice]

  private enum Phase { case scanning, review, uninstalling, results }
  @State private var phase = Phase.scanning
  @State private var apps: [InstalledSimulatorApp] = []
  @State private var selected: Set<InstalledSimulatorApp> = []
  @State private var confirming = false
  @State private var scanIssues: [String] = []

  private var busy: Bool { phase == .scanning || phase == .uninstalling }
  private var reviewed: [InstalledSimulatorApp] { apps.filter(selected.contains) }
  private var removed: [InstalledSimulatorApp] {
    reviewed.filter { model.uninstalledApps[$0.udid]?.contains($0) == true }
  }
  private var targets: [SimulatorDevice] {
    let ids = Set(reviewed.map(\.udid))
    return devices.filter { ids.contains($0.udid) }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Text("Apps over 100 MB").font(.title2.bold())
        Spacer()
        Text("Selected simulators: \(devices.count)").foregroundStyle(.secondary)
      }
      Text(
        "Each installation includes the app, Documents and other private data. Shared groups and extensions are excluded. APFS sharing can reduce the space freed."
      )
      .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      if busy {
        progress
      } else if phase == .review {
        HStack {
          Toggle(
            "Select All",
            isOn: Binding(
              get: { !apps.isEmpty && selected.count == apps.count },
              set: { selected = $0 ? Set(apps) : [] })
          )
          .toggleStyle(.checkbox).disabled(apps.isEmpty)
          Spacer()
          Text("\(apps.count) found · \(size(apps))").monospacedDigit()
        }
      } else {
        Text(
          "Confirmed uninstalled: \(removed.count) of \(selected.count) · \(size(removed)) before removal"
        )
        .font(.headline)
      }

      List {
        ForEach(scanIssues, id: \.self) { issue in
          Label(issue, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
        }
        if phase == .results {
          ForEach(targets) { device in
            if let issue = model.appStorageErrors[device.udid] {
              Text("\(device.name): \(issue)").foregroundStyle(.red).textSelection(.enabled)
            }
          }
        }
        if phase == .review && apps.isEmpty {
          Text("No eligible installations found.").foregroundStyle(.secondary)
        }
        if phase == .scanning {
          ForEach(devices) { device in
            HStack {
              Text(device.name)
              Spacer()
              Text(
                model.activeOperations[device.udid]
                  ?? (model.appStorageSnapshots[device.udid] == nil ? "Incomplete" : "Scanned")
              ).foregroundStyle(.secondary)
            }
          }
        } else {
          ForEach(phase == .review ? apps : reviewed, id: \.self) { app in
            row(app)
          }
        }
      }
      .listStyle(.bordered)
      if phase == .review {
        Label(
          "Uninstalling permanently deletes the selected apps and their private data, including Documents. There is no automatic backup.",
          systemImage: "exclamationmark.triangle.fill"
        )
        .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
      } else if phase == .results && removed.count < selected.count {
        Text("Some removals could not be confirmed. Refresh to check what remains.")
          .foregroundStyle(.orange)
      }
      HStack {
        Button("Close", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction).disabled(busy)
        Button("Refresh") { Task { await scan() } }
          .disabled(busy || !model.operations.canReserve(devices))
        Spacer()
        if phase == .review {
          Text("\(selected.count) selected · \(size(reviewed))").monospacedDigit()
          Button("Uninstall Selected…", role: .destructive) { confirming = true }
            .buttonStyle(.borderedProminent).tint(.red).fontWeight(.bold)
            .disabled(selected.isEmpty || !model.operations.canReserve(targets))
        }
      }
    }
    .padding(22)
    .frame(width: 760, height: 540)
    .interactiveDismissDisabled(busy)
    .task { await scan() }
    .alert("Permanently uninstall \(selected.count) app installations?", isPresented: $confirming) {
      Button("Cancel", role: .cancel) {}
      Button("Uninstall", role: .destructive) {
        let confirmed = reviewed
        phase = .uninstalling
        Task {
          await model.uninstallLargeApps(confirmed, on: devices)
          phase = .results
        }
      }
    } message: {
      Text(
        "Selected size: \(size(reviewed)) across \(targets.count) simulators. Apps, Documents and private data will be lost. Shared App Group data may remain. Stopped simulators may briefly boot. This cannot be undone."
      )
    }
  }

  @ViewBuilder private var progress: some View {
    let active = phase == .scanning ? devices : targets
    if let batch = active.compactMap({ model.batch(for: $0) }).first(where: { !$0.isDiskAnalysis })
    {
      HStack {
        Text(batch.action)
        ProgressView(value: batch.fraction)
        Text("\(batch.completed) of \(batch.total)").monospacedDigit()
        StopBatchButton(progress: batch)
      }
    } else {
      ProgressView().controlSize(.small)
    }
  }

  private func row(_ app: InstalledSimulatorApp) -> some View {
    HStack(spacing: 12) {
      if phase == .review {
        Toggle(
          app.name,
          isOn: Binding(
            get: { selected.contains(app) },
            set: { if $0 { selected.insert(app) } else { selected.remove(app) } })
        )
        .toggleStyle(.checkbox).labelsHidden()
      }
      VStack(alignment: .leading) {
        Text(app.name).fontWeight(.medium)
        Text(app.bundleID).font(.caption).foregroundStyle(.secondary)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      VStack(alignment: .leading) {
        Text(devices.first { $0.udid == app.udid }?.name ?? app.udid)
        Text(app.udid).font(.caption2).foregroundStyle(.secondary)
        if phase == .uninstalling, let stage = model.activeOperations[app.udid] {
          Text(stage).font(.caption).foregroundStyle(.secondary)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      if phase != .review {
        if model.uninstalledApps[app.udid]?.contains(app) == true {
          Label("Removed", systemImage: "checkmark.circle").foregroundStyle(.green)
        } else if phase == .results {
          Text("Unconfirmed").foregroundStyle(.orange)
        }
      }
      Text(size([app])).monospacedDigit()
    }
    .padding(.vertical, 4)
  }

  private func scan() async {
    phase = .scanning
    apps = []
    selected = []
    scanIssues = []
    await model.inspectApps(devices)
    for device in devices {
      guard let snapshot = model.appStorageSnapshots[device.udid] else {
        let reason = model.appStorageErrors[device.udid] ?? "Scan incomplete."
        scanIssues.append("\(device.name): \(reason)")
        continue
      }
      if snapshot.apps.contains(where: { !$0.hasCompleteSize }) {
        scanIssues.append("\(device.name): Apps with incomplete sizes were skipped.")
      }
      apps += snapshot.apps.filter { $0.isLargeApp && $0.deviceSet == device.deviceSet }
    }
    apps.sort { $0.totalBytes > $1.totalBytes }
    phase = .review
  }

  private func size(_ apps: [InstalledSimulatorApp]) -> String {
    let bytes = apps.reduce(Int64(0)) { $0 + $1.totalBytes }
    let megabytes = Double(bytes) / 1_000_000
    return megabytes.formatted(.number.precision(.fractionLength(0...1))) + " MB"
  }
}
