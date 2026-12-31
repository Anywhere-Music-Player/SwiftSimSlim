import AppKit
import SwiftUI

struct SimulatorRow: View {
  @Environment(AppModel.self) private var model
  let device: SimulatorDevice
  let diskCleanupCategories: [DiskCleanupCategory]
  @Binding var managementSheet: SimulatorManagementSheet?

  let previewSize: PreviewSize?
  var columns: SimulatorColumns = .regular

  private var isSelected: Bool { model.selectedUDIDs.contains(device.udid) }
  private var operation: String? { model.activeOperations[device.udid] }
  private var isAnalyzingDisk: Bool {
    model.operations.entries[device.udid]?.ticket.action == .analyze
  }

  var body: some View {
    VStack(spacing: 7) {
      if let pending = model.serviceRestartRequired[device.udid], !pending.isEmpty {
        DisclosureGroup {
          ForEach(pending, id: \.self) { label in Text(label).font(.caption.monospaced()) }
          Button("Restart Simulator") { Task { await model.restartSimulator(device) } }
            .disabled(!device.isBooted || model.isOperating(device))
        } label: {
          Label(
            "\(pending.count) enabled services could not load · restart may be needed",
            systemImage: "exclamationmark.triangle"
          )
          .font(.caption).foregroundStyle(.orange)
        }
      }
      HStack(spacing: columns.spacing) {
        Button {
          model.toggleSelection(device.udid)
        } label: {
          Image(systemName: isSelected ? "checkmark.square.fill" : "square")
            .font(.title3)
            .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
            .frame(width: columns.selection, height: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("select-\(device.udid)")
        .accessibilityLabel("Select \(device.name)")

        HStack(spacing: 10) {
          if let previewSize {
            ScreenThumbnail(device: device, compact: true)
              .frame(width: previewSize.tableSize.width, height: previewSize.tableSize.height)
          } else {
            Image(systemName: "iphone")
              .font(.system(size: 19, weight: .medium))
              .foregroundStyle(device.isBooted ? Color.blue : Color.secondary)
              .frame(width: 35, height: 35)
              .background(
                (device.isBooted ? Color.blue : Color.secondary).opacity(0.09),
                in: RoundedRectangle(cornerRadius: 9))
          }
          VStack(alignment: .leading, spacing: 2) {
            Text(device.name)
              .font(.subheadline.weight(.semibold)).lineLimit(1).help(device.name)
            HStack(spacing: 5) {
              Text(device.udid)
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .textSelection(.enabled)

              Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(device.udid, forType: .string)
              } label: {
                Image(systemName: "doc.on.doc")
                  .font(.system(size: 9, weight: .medium))
                  .frame(width: 14, height: 14)
              }
              .buttonStyle(.plain)
              .foregroundStyle(.secondary)
              .help("Copy UDID")
              .accessibilityLabel("Copy UDID for \(device.name)")
            }
          }
        }
        .frame(minWidth: columns.simulator, maxWidth: .infinity, alignment: .leading)

        Text("iOS \(device.osVersion)").lineLimit(1).help("iOS \(device.osVersion)")
          .font(.subheadline)
          .frame(width: columns.runtime, alignment: .leading)

        BootStateView(isBooted: device.isBooted)
          .frame(width: columns.boot, alignment: .leading)

        ServiceStateView(
          state: model.slimState(for: device),
          isCached: model.stateIsCached(for: device),
          operation: isAnalyzingDisk ? nil : operation
        )
        .frame(width: columns.services, alignment: .leading)

        Text(isAnalyzingDisk ? "Analyzing…" : model.diskSizeText(for: device))
          .font(.subheadline.monospacedDigit())
          .foregroundStyle(model.diskSizes[device.udid] == nil ? .tertiary : .secondary)
          .frame(width: columns.disk, alignment: .leading)
          .help("Current allocated size of this simulator on disk")

        Group {
          if device.isBooted, let measurement = model.measurements[device.udid] {
            MemoryDetailsButton(
              measurement: measurement, device: device,
              monitor: {
                managementSheet = .servicesMonitor(device)
              }
            ) {
              managementSheet = .servicePreview([device], unslim: false)
            }
          } else if device.isBooted, let error = device.memoryError {
            Text("N/A").foregroundStyle(.secondary).help(error)
          } else {
            Text("—")
              .foregroundStyle(.tertiary)
          }
        }
        .frame(width: columns.ram, alignment: .leading)

        Menu {
          SimulatorActions(
            device: device, diskCleanupCategories: diskCleanupCategories,
            managementSheet: $managementSheet)
        } label: {
          Image(systemName: "ellipsis")
            .frame(width: 20)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .frame(width: columns.menu)
      }

      if let operation, !isAnalyzingDisk {
        HStack(spacing: 8) {
          ProgressView()
            .controlSize(.small)
          Text(operation)
          if let started = model.operationStarted[device.udid] {
            Text(started, style: .timer).monospacedDigit().foregroundStyle(.secondary)
          }
          Spacer()
          Text("Booting and rebooting can take a few minutes")
            .foregroundStyle(.tertiary)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.leading, 48)
      }
    }
    .padding(.horizontal, columns.inset)
    .padding(.vertical, 9)
    .background(isSelected ? Color.accentColor.opacity(0.075) : Color.clear)
  }

}

private struct MemoryDetailsButton: View {
  @Environment(AppModel.self) private var model
  let measurement: SimulatorMeasurement
  let device: SimulatorDevice
  let monitor: () -> Void
  let reviewServices: () -> Void
  @State private var showsDetails = false
  @State private var confirmRebuild = false

  var body: some View {
    Button {
      showsDetails = true
    } label: {
      HStack(spacing: 3) {
        Text(measurement.residentText)
          .font(.subheadline.monospacedDigit())
        if measurement.hasCacheWarning {
          Image(systemName: "exclamationmark.triangle.fill")
            .foregroundStyle(.orange)
        }
      }
      .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(
      measurement.hasCacheWarning
        ? "Resident RAM, \(measurement.residentText), system library warning"
        : "Resident RAM, \(measurement.residentText)"
    )
    .help("Estimated resident RAM. Click for the memory breakdown.")
    .popover(isPresented: $showsDetails) {
      VStack(alignment: .leading, spacing: 8) {
        Text("Memory · \(device.name)").font(.headline)
        Button("Services Monitor…") {
          showsDetails = false
          monitor()
        }.disabled(model.isOperating(device))
        LabeledContent("Resident RAM", value: measurement.residentText)
        LabeledContent("Compressed or swapped", value: measurement.compressedOrSwappedText)
        LabeledContent("Process footprint", value: measurement.footprintText)
        Text(
          "Resident RAM counts shared pages once across these \(measurement.processes) processes. Some pages may also be shared with other simulators. Compressed or swapped is the original size of those pages. Process footprint includes compressed pages."
        ).font(.caption).foregroundStyle(.secondary)
        Divider()
        LabeledContent("Shared cache", value: (measurement.runtimeCache ?? .unknown).rawValue)
        if measurement.runtimeCache == .missing {
          Text(
            "Without the shared cache, processes may load separate copies of system libraries and use more RAM."
          )
        }
        Button(model.rebuildingCache ? "Requesting shared cache…" : "Rebuild Shared Cache") {
          confirmRebuild = true
        }
        .disabled(
          measurement.runtimeCache != .missing || model.rebuildingCache || model.isOperating(device)
        )
        .alert("Rebuild shared cache for iOS \(device.osVersion)?", isPresented: $confirmRebuild) {
          Button("Cancel", role: .cancel) {}
          Button("Rebuild Shared Cache") {
            showsDetails = false
            Task { await model.rebuildSharedCache(for: device) }
          }
        } message: {
          Text(
            "CoreSimulator will build the missing cache on this Mac for all simulators using this runtime. This uses disk space and may take several minutes. Apps and data are preserved. Restart running simulators yourself once the cache is ready."
          )
        }
        if measurement.runtimeCache != .missing {
          Text("Rebuilding is available only when the cache is confirmed missing.")
            .font(.caption).foregroundStyle(.secondary)
        }
        if measurement.sharedCacheUnshared == true && measurement.runtimeCache != .missing {
          Divider()
          Text("System libraries may be using extra RAM").font(.headline)
          Text(
            "macOS may keep private copies of library pages for each process. There is no known simulator setting to force sharing."
          )
          if let disabled = device.managedDisabled {
            if disabled < device.managedTotal {
              Text("Disabling optional services can reduce the number of processes using RAM.")
              Button("Review Optional Services…") {
                showsDetails = false
                reviewServices()
              }
              .disabled(model.isOperating(device))
            } else {
              Text("All optional services managed by SwiftSimSlim are already disabled.")
            }
          }
          Link(
            "Shared cache investigation",
            destination: URL(string: "https://github.com/MobAI-App/simslim/issues/73")!)
        }
      }
      .padding()
      .frame(width: 320, alignment: .leading)
      .fixedSize(horizontal: false, vertical: true)
    }
  }
}

struct SimulatorActions: View {
  @Environment(AppModel.self) private var model
  let device: SimulatorDevice
  let diskCleanupCategories: [DiskCleanupCategory]
  @Binding var managementSheet: SimulatorManagementSheet?
  private var isSelected: Bool { model.selectedUDIDs.contains(device.udid) }

  var body: some View {
    Section("Power") {
      if device.isBooted {
        Button {
          Task { await model.shutdownSimulators([device]) }
        } label: {
          Label("Shut Down Simulator", systemImage: "power")
        }
      } else {
        Button {
          Task { await model.bootSimulators([device]) }
        } label: {
          Label("Boot Simulator", systemImage: "power")
        }
      }
    }
    .disabled(model.isOperating(device))

    Section("Service Profile") {
      Button {
        managementSheet = .servicesMonitor(device)
      } label: {
        Label("Services Monitor…", systemImage: "waveform.path.ecg")
      }.disabled(!device.isBooted)
      Button {
        managementSheet = .slimmingRecommendation([device])
      } label: {
        Label("Slim Simulator", systemImage: "minus.circle")
      }
      if device.canPrepareOffline {
        Button("Slim Without Booting…") { managementSheet = .offlinePreview([device]) }
      }

      Button {
        managementSheet = .servicePreview([device], unslim: true)
      } label: {
        Label("Unslim Simulator", systemImage: "plus.circle")
      }
      Button("Preview Service Changes…") {
        managementSheet = .servicePreview([device], unslim: false)
      }
      if model.monitorsIdleServices(device)
        || device.managedDisabled == ServiceCatalog.slimmable.count
      {
        Toggle(
          "Stop Idle Services",
          isOn: Binding(
            get: { model.monitorsIdleServices(device) },
            set: { model.setIdleMonitoring($0, for: device) })
        )
        .help("While SwiftSimSlim runs, stop disabled services that appear idle for 30 seconds.")
      }
      SavedStateActions(device: device)
    }
    .disabled(model.isOperating(device))

    Section("Disk Space") {
      Button("Manage Apps & Data…") { managementSheet = .appStorage(device) }
        .disabled(model.isOperating(device))
      Button(role: .destructive) {
        managementSheet = .diskCleanup([device], diskCleanupCategories)
      } label: {
        Label("Clean Disk Data", systemImage: "externaldrive.badge.xmark")
      }
      .disabled(!model.canCleanDisk([device]))
    }
    .disabled(model.isOperating(device))

    Section("Simulator") {
      Button {
        managementSheet = .clone(device)
      } label: {
        Label("Clone Simulator", systemImage: "plus.square.on.square")
      }

      Button {
        managementSheet = .rename(device)
      } label: {
        Label("Rename Simulator", systemImage: "pencil")
      }
    }
    .disabled(model.isOperating(device))

    Section("Finder") {
      Button {
        openInFinder(simulatorDirectoryURL)
      } label: {
        Label("Show Simulator in Finder", systemImage: "folder")
      }

      Button {
        openInFinder(appDataContainersURL)
      } label: {
        Label("Show App Data Containers in Finder", systemImage: "folder.badge.gearshape")
      }
    }

    Section("Status") {
      Button {
        Task { await model.refresh() }
      } label: {
        Label("Refresh Simulator Status", systemImage: "arrow.clockwise")
      }

      Button {
        Task { await model.measure(device) }
      } label: {
        Label("Refresh RAM", systemImage: "memorychip")
      }
      .disabled(!device.isBooted || model.isOperating(device))
    }

    Section("Selection") {
      Button(isSelected ? "Deselect Simulator" : "Select Simulator") {
        model.toggleSelection(device.udid)
      }
    }

    Section("Destructive Actions") {
      Button(role: .destructive) {
        managementSheet = .erase([device])
      } label: {
        Label("Erase Simulator", systemImage: "eraser")
      }

      Button(role: .destructive) {
        managementSheet = .delete([device])
      } label: {
        Label("Delete Simulator", systemImage: "trash")
      }
    }
    .disabled(model.isOperating(device))
  }

  private var simulatorDirectoryURL: URL {
    FileManager.default.homeDirectoryForCurrentUser
      .appendingPathComponent("Library/Developer/CoreSimulator/Devices", isDirectory: true)
      .appendingPathComponent(device.udid, isDirectory: true)
  }

  private var appDataContainersURL: URL {
    simulatorDirectoryURL
      .appendingPathComponent("data", isDirectory: true)
      .appendingPathComponent("Containers/Data/Application", isDirectory: true)
  }

  private func openInFinder(_ url: URL) {
    var isDirectory: ObjCBool = false
    guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
      isDirectory.boolValue
    else {
      model.presentedError = PresentedError(
        message: "The directory for \(device.name) does not exist at \(url.path)."
      )
      return
    }
    guard NSWorkspace.shared.open(url) else {
      model.presentedError = PresentedError(
        message: "Finder could not open \(url.path)."
      )
      return
    }
  }
}

struct BootStateView: View {
  let isBooted: Bool

  var body: some View {
    HStack(spacing: 6) {
      Circle()
        .fill(isBooted ? Color.green : Color.gray)
        .frame(width: 7, height: 7)
      Text(isBooted ? "Booted" : "Shutdown")
        .font(.subheadline)
        .foregroundStyle(isBooted ? Color.primary : Color.secondary)
    }
  }
}

struct ServiceStateView: View {
  let state: ServiceSlimState
  let isCached: Bool
  let operation: String?

  var body: some View {
    HStack(spacing: 8) {
      if operation != nil {
        ProgressView()
          .controlSize(.small)
          .frame(width: 17)
      } else {
        Image(systemName: state.systemImage)
          .font(.system(size: 18, weight: .semibold))
          .foregroundStyle(.secondary)
          .frame(width: 17)
      }
      VStack(alignment: .leading, spacing: 1) {
        Text(operation == nil ? state.title : "Changing…")
          .font(.subheadline.weight(.medium))
          .lineLimit(1)
        if isCached && operation == nil {
          Text("last verified")
            .font(.system(size: 9))
            .foregroundStyle(.tertiary)
        }
      }
    }
    .help(
      isCached
        ? "Last verified while booted; launchd state cannot be queried live while this simulator is shutdown."
        : state.title
    )
    .accessibilityLabel("Service slimming: \(state.title)")
  }

}
