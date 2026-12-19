import SwiftUI

struct ServicesMonitorView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  let device: SimulatorDevice
  @State private var history = ServiceHistory()
  @State private var search = ""
  @State private var filter = Filter.managed
  @State private var error: String?

  private enum Filter: String, CaseIterable {
    case managed = "Managed"
    case running = "Running"
    case remaining = "Running while disabled"
    case stopped = "Auto-stopped"
    case all = "All observed"
  }

  var body: some View {
    let rows = history.rows(
      stops: model.idleStops[device.udid] ?? [:], includeManaged: filter == .managed)
    let profile = model.settings.disabled
    let visible = rows.filter { row in
      guard
        search.isEmpty || row.id.localizedCaseInsensitiveContains(search)
          || row.pid.map(String.init) == search
      else { return false }
      switch filter {
      case .managed: return ServiceCatalog.managed.contains(row.id)
      case .running: return row.pid != nil
      case .remaining: return row.pid != nil && row.disabled
      case .stopped: return row.stopped != nil
      case .all: return true
      }
    }
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        VStack(alignment: .leading, spacing: 4) {
          Text("Services Monitor").font(.title2.bold())
          Text(device.name + " · iOS " + device.osVersion).foregroundStyle(.secondary)
        }
        Spacer()
        if let time = history.sample?.time {
          Text("Updated \(time, style: .time)").foregroundStyle(.secondary)
        }
        Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
      }
      if let error {
        Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
      }
      if let disabled = history.sample?.disabled,
        !disabled.isDisjoint(with: ["com.apple.voiced", "com.apple.accessibility.axassetsd"])
      {
        Label(
          "Voice services are disabled. Reapply your service profile to restore them.",
          systemImage: "speaker.slash"
        )
        .foregroundStyle(.orange)
      }
      HStack {
        Picker("Filter", selection: $filter) {
          ForEach(Filter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }.pickerStyle(.segmented).labelsHidden().fixedSize()
        TextField("Service or PID", text: $search).textFieldStyle(.roundedBorder)
      }
      Table(visible) {
        TableColumn("Service") { row in
          Text(ServiceCatalog.HighRisk(rawValue: row.id)?.title ?? row.id)
            .lineLimit(1).truncationMode(.middle).help(row.id).textSelection(.enabled)
        }
        TableColumn("PID") { row in
          Text(row.pid.map(String.init) ?? "Stopped").monospacedDigit()
        }.width(62)
        TableColumn("Resident RAM") { row in
          Text(
            row.bytes.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .memory) }
              ?? "N/A"
          ).monospacedDigit()
        }.width(100)
        TableColumn("Simulator") { row in
          Text(row.disabled ? "Off" : "On")
            .foregroundStyle(row.disabled && row.pid != nil ? Color.orange : Color.primary)
        }.width(76)
        TableColumn("Profile") { row in
          if ServiceCatalog.managed.contains(row.id) {
            let off = profile.contains(row.id)
            Text(off ? "Off" : "On")
              .foregroundStyle(off != row.disabled ? Color.orange : Color.secondary)
              .help(off != row.disabled ? "Differs from this simulator" : "Matches this simulator")
          } else {
            Text("N/A").foregroundStyle(.secondary)
          }
        }.width(62)
        TableColumn("Last seen") { row in
          Text(row.lastSeen?.formatted(date: .omitted, time: .standard) ?? "N/A")
        }.width(96)
        TableColumn("Auto-stopped") { row in
          Text(row.stopped?.formatted(date: .omitted, time: .standard) ?? "N/A")
        }.width(100)
      }
      .overlay {
        if history.sample == nil && error == nil {
          ProgressView()
        } else if visible.isEmpty {
          Text("No matching services").foregroundStyle(.secondary)
        }
      }
      Text(
        "\(visible.count) shown · Simulator shows which services are allowed now. Profile shows what will apply next. A PID means the process is running. Shared memory can appear in multiple rows."
      )
      .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
    .padding(20)
    .frame(
      minWidth: 840, idealWidth: 920, maxWidth: .infinity, minHeight: 400, idealHeight: 570,
      maxHeight: .infinity
    )
    .task(id: device.udid) {
      while !Task.isCancelled {
        do {
          let sample = try await model.serviceSample(for: device)
          try Task.checkCancellation()
          history.update(sample)
          error = nil
        } catch {
          if Task.isCancelled { return }
          self.error = "Update failed. " + error.localizedDescription
        }
        do { try await Task.sleep(for: .seconds(5)) } catch { return }
      }
    }
  }
}
