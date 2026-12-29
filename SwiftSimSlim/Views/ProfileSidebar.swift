import AppKit
import SwiftUI

struct ProfileSidebar: View {
  @Environment(AppModel.self) private var model
  @Binding var mode: SlimmingMode
  let showSettings: (SettingsPage) -> Void
  @State private var largeApps: DiskDeviceSelection?
  @State private var appStorageDevice: SimulatorDevice?
  @State private var eraseDevice: SimulatorDevice?
  @State private var blackWallpaper: DiskDeviceSelection?
  @State private var wallpaperCleanup: DiskDeviceSelection?
  // The system application icon can remain cached after replacing a local build.
  private static let appIcon: NSImage =
    Bundle.main.url(forResource: "AppIcon", withExtension: "icns")
    .flatMap { NSImage(contentsOf: $0) } ?? NSApplication.shared.applicationIconImage

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        Image(nsImage: Self.appIcon)
          .resizable()
          .interpolation(.high)
          .scaledToFit()
          .frame(width: 46, height: 46)
        VStack(alignment: .leading, spacing: 2) {
          Text("SwiftSimSlim")
            .font(.title2.bold())
          Text(mode == .memory ? "Service slimming · reversible" : "Disk analysis & cleanup")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        Spacer()
      }
      .padding(18)

      Picker("Slimming mode", selection: $mode) {
        ForEach(SlimmingMode.allCases) { option in
          Text(option.rawValue).tag(option)
        }
      }
      .pickerStyle(.segmented)
      .labelsHidden()
      .padding(.horizontal, 16)
      .padding(.bottom, 14)

      Divider()

      ScrollView {
        Group {
          if mode == .memory {
            memoryContent
          } else {
            diskContent
          }
        }
        .padding(16)
      }
      .frame(minHeight: 0, maxHeight: .infinity)
      .accessibilityIdentifier("profile-sidebar-scroll")
      Divider()
      HStack {
        settingsButton(
          mode == .memory ? .memory : .disk,
          mode == .memory ? "Memory Settings…" : "Cleanup Settings…")
        Spacer()
        settingsButton(.general, "Settings…").labelStyle(.iconOnly).help("Settings (⌘,)")
      }.padding(14)
    }
    .background(.regularMaterial)
  }

  private var sortedDiskCategories: [DiskCleanupCategory] {
    // Keep controls in catalog order as selections and analysis results change.
    model.diskCleanupCategories.filter(\.canClean)
  }

  private var memoryContent: some View {
    VStack(alignment: .leading, spacing: 15) {
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          Text(model.settings.isMaximumSlim ? "Maximum Slim" : "Custom profile")
            .font(.headline)
          Spacer()
          Text("\(model.disabledDaemonCount) / \(ServiceCatalog.slimmable.count)")
            .font(.callout.monospacedDigit())
        }
        ProgressView(
          value: Double(model.disabledDaemonCount), total: Double(ServiceCatalog.slimmable.count))
        Text("Optional services to disable").font(.caption).foregroundStyle(.secondary)
        HighRiskSummary(disabled: model.settings.disabled).font(.callout)
        settingsButton(.compatibility, "Compatibility…")
      }
      .padding(12)
      .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))

      stateLegend
      let devices = model.selectedDevices
      let enabled = devices.filter { model.monitorsIdleServices($0) }.count
      VStack(alignment: .leading, spacing: 4) {
        Toggle(
          "Stop Idle Services",
          isOn: Binding(
            get: { !devices.isEmpty && enabled == devices.count },
            set: { value in
              for device in devices { model.setIdleMonitoring(value, for: device) }
            })
        )
        .toggleStyle(.checkbox)
        .fontWeight(.semibold)
        .disabled(
          devices.isEmpty || devices.contains { model.isOperating($0) || $0.deviceSet == nil }
        )
        .accessibilityIdentifier("stop-idle-services")
        Text(
          devices.isEmpty
            ? "Select simulators to manage idle checks."
            : "Enabled on \(enabled) of \(devices.count) selected. Requires Maximum Slim and an open app."
        )
        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }
      if !model.activeOperations.isEmpty {
        Text(
          "Profile changes apply to new operations. Running and queued operations keep their original settings."
        )
        .font(.caption)
        .foregroundStyle(.secondary)
      }

      if !model.effectiveKeptLabels.isEmpty {
        Text("Services to keep").font(.headline)
        ForEach(model.categories) { category in
          let count = category.labels.filter(model.serviceIsKept).count
          if count > 0 {
            LabeledContent(category.name, value: "\(count) / \(category.labels.count)")
              .font(.callout)
          }
        }
      }
    }
  }

  private func settingsButton(_ page: SettingsPage, _ title: String) -> some View {
    Button {
      showSettings(page)
    } label: {
      Label(title, systemImage: page.symbol)
    }.accessibilityIdentifier("open-settings-" + page.rawValue)
  }

  private var diskContent: some View {
    VStack(alignment: .leading, spacing: 14) {
      VStack(alignment: .leading, spacing: 5) {
        HStack {
          Text("Cleanup")
            .font(.headline)
          Spacer()
          Text(model.selectedDiskCleanupSizeText())
            .font(.caption.monospacedDigit().weight(.semibold))
            .foregroundStyle(model.diskAnalysisCoversSelection ? Color.orange : Color.secondary)
        }
        if model.diskAnalysisCoversSelection {
          LabeledContent("Total on Disk", value: model.selectedDiskTotalSizeText)
            .font(.subheadline.weight(.semibold))
        }
      }

      VStack(alignment: .leading, spacing: 8) {
        ForEach(sortedDiskCategories) { category in
          DiskCleanupCategoryToggle(
            category: category,
            onCleanWallpaper: {
              wallpaperCleanup = DiskDeviceSelection(devices: model.selectedDevices)
            },
            onBlackWallpaper: {
              blackWallpaper = DiskDeviceSelection(devices: model.selectedDevices)
            })
        }
      }

      VStack(alignment: .leading, spacing: 6) {
        Label("Large Apps", systemImage: "exclamationmark.triangle.fill")
          .font(.headline).foregroundStyle(.orange)
        Text("Uninstall apps over 100 MB and delete their private data. Separate from Clean Disk.")
          .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        Button("Review Large Apps…") {
          largeApps = DiskDeviceSelection(devices: model.selectedDevices)
        }
        .disabled(!model.canOperateOnSelection)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(10)
      .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
      .sheet(item: $largeApps) { LargeAppsView(devices: $0.devices) }

      if model.diskAnalysisCoversSelection {
        VStack(alignment: .leading, spacing: 8) {
          Text("Retained Storage")
            .font(.headline)
          ForEach(model.diskStorageRows) { storage in
            DiskStorageRow(
              storage: storage,
              sizeText: model.diskStorageSizeText(for: storage.id),
              canManageApps: model.selectedDevices.count == 1 && model.canOperateOnSelection,
              onManageApps: { appStorageDevice = model.selectedDevices.first },
              onErase: { eraseDevice = model.selectedDevices.first }
            )
          }
        }
      }

      Color.clear.frame(height: 0)
        .sheet(item: $blackWallpaper) { selection in
          BlackWallpaperConfirmationSheet(devices: selection.devices) { restoreBoot in
            Task {
              await model.enableBlackWallpaper(selection.devices, preserveBootState: restoreBoot)
            }
          }
        }
        .sheet(item: $wallpaperCleanup) { selection in
          WallpaperCleanupConfirmationSheet(devices: selection.devices) {
            Task { await model.cleanDisk(selection.devices, categoryIDs: ["wallpaper-cache"]) }
          }
        }
        .sheet(item: $appStorageDevice) { device in AppStorageView(device: device) }
        .sheet(item: $eraseDevice) { device in
          SimulatorDestructiveSheet(action: .erase, devices: [device]) {
            Task { await model.eraseSimulators([device]) }
          }
        }

    }
  }

  private var stateLegend: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("Service state")
        .font(.headline)
      HStack(spacing: 13) {
        LegendItem(icon: "circle.fill", label: "Stock")
        LegendItem(icon: "circle.lefthalf.filled", label: "Partial")
        LegendItem(icon: "circle", label: "Slim")
      }
      .foregroundStyle(.secondary)
    }
  }
}

private struct DiskDeviceSelection: Identifiable {
  let id = UUID()
  let devices: [SimulatorDevice]
}

struct DiskCleanupCategoryToggle: View {
  @Environment(AppModel.self) private var model
  let category: DiskCleanupCategory
  var onCleanWallpaper: (() -> Void)?
  var onBlackWallpaper: (() -> Void)?

  private var isSelected: Binding<Bool> {
    Binding(
      get: { model.selectedDiskCleanupCategoryIDs.contains(category.id) },
      set: { model.setDiskCleanupCategory(category, selected: $0) }
    )
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 8) {
        Toggle(category.name, isOn: isSelected)
          .toggleStyle(.checkbox).font(.callout)
        Spacer(minLength: 0)
        Text(model.diskCleanupSizeText(for: category.id))
          .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
      }
      if category.id == "wallpaper-cache", let onCleanWallpaper {
        Button("Clean Wallpaper Cache…", role: .destructive, action: onCleanWallpaper)
          .buttonStyle(.borderedProminent)
          .tint(.red)
          .fontWeight(.bold)
          .disabled(
            !model.canOperateOnSelection || !model.diskAnalysisCoversSelection
              || model.diskCleanupBytes(
                for: model.selectedDevices, categoryIDs: ["wallpaper-cache"]) == 0
          )
      }

      if category.id == "wallpaper-cache", let onBlackWallpaper {
        Button(
          "Disable Wallpapers…", role: .destructive, action: onBlackWallpaper
        )
        .buttonStyle(.borderedProminent)
        .tint(.red)
        .fontWeight(.bold)
        .disabled(!model.canOperateOnSelection)
      }

    }
    .padding(10)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 9))
    .help(category.downside + " " + category.recovery)
  }
}

struct DiskStorageRow: View {
  let storage: SimulatorDiskStorageMeasurement
  let sizeText: String
  var canManageApps = false
  var onManageApps: (() -> Void)?
  var onErase: (() -> Void)?

  var body: some View {
    VStack(alignment: .leading, spacing: 9) {
      HStack(alignment: .top, spacing: 9) {
        Image(systemName: storage.systemImage)
          .foregroundStyle(.secondary)
          .frame(width: 17)

        VStack(alignment: .leading, spacing: 2) {
          Text(storage.name)
            .font(.subheadline.weight(.medium))
            .help(storage.description)
        }

        Spacer(minLength: 8)

        Text(sizeText)
          .font(.caption.monospacedDigit().weight(.semibold))
          .foregroundStyle(.secondary)
      }
      if storage.id == "apps-and-data", let onManageApps {
        Button("Manage Apps & Data…", action: onManageApps)
          .disabled(!canManageApps)
          .help("Select one simulator to manage its apps")
      }
      if ["other-system-data", "system-assets"].contains(storage.id), let onErase {
        Button("Erase Simulator…", role: .destructive, action: onErase)
          .buttonStyle(.borderedProminent)
          .tint(.red)
          .fontWeight(.bold)
          .disabled(!canManageApps)
          .help("Resets all apps, settings, and user data after confirmation")
      }
    }
    .padding(9)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 9))
  }
}

struct LegendItem: View {
  let icon: String
  let label: String

  var body: some View {
    Label(label, systemImage: icon)
      .font(.caption)
  }
}

#if DEBUG
  #Preview("Storage controls") {
    let sampleApps = SimulatorDiskStorageMeasurement(
      id: "apps-and-data", name: "Apps & Data",
      description: "Installed apps and their support data. Documents are listed separately.",
      bytes: 595_500_000)
    let model = AppModel.preview(
      diskPlan: .init(
        udid: "00000000-0000-0000-0000-000000000001", totalBytes: 4_140_000_000,
        cleanableBytes: 3_396_000_000,
        categories: [.init(id: "wallpaper-cache", bytes: 3_396_000_000, targets: 100)],
        storage: []))
    VStack(alignment: .leading, spacing: 14) {
      Text("Cleanup").font(.headline)
      if let category = DiskStore.categories.first(where: { $0.id == "wallpaper-cache" }) {
        DiskCleanupCategoryToggle(category: category, onCleanWallpaper: {})
      }
      Text("Retained Storage").font(.headline)
      DiskStorageRow(
        storage: sampleApps, sizeText: sampleApps.sizeText,
        canManageApps: true, onManageApps: {})
    }
    .padding(16)
    .frame(width: 380)
    .environment(model)
  }
  #Preview("Advanced cleanup controls") {
    let model = AppModel.preview(
      diskPlan: .init(
        udid: "00000000-0000-0000-0000-000000000001", totalBytes: 4_115_000_000,
        cleanableBytes: 3_669_000_000,
        categories: [
          .init(id: "required-siri-assets", bytes: 1_381_593_088, targets: 10),
          .init(id: "system-models", bytes: 292_000_000, targets: 11),
          .init(id: "intelligence-data", bytes: 127_578_112, targets: 3),
        ], storage: []))
    VStack(alignment: .leading, spacing: 10) {
      ForEach(
        DiskStore.categories.filter {
          ["required-siri-assets", "system-models", "intelligence-data"].contains($0.id)
        }
      ) { category in
        DiskCleanupCategoryToggle(category: category)
      }
      DiskStorageRow(
        storage: .init(
          id: "other-system-data", name: "Other System Data",
          description:
            "Remaining system containers and durable data, including Health, Home, and Shortcuts. Use Erase to reset the whole simulator.",
          bytes: 235_708_416), sizeText: "235.7 MB",
        canManageApps: true, onErase: {})
    }
    .padding(16).frame(width: 400).environment(model)
  }
#endif
