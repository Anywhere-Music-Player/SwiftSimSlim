import AppKit
import SwiftUI

struct ContentView: View {
  @Environment(AppModel.self) private var model
  @AppStorage("simulatorLayout") private var layout = SimulatorLayout.table
  @AppStorage("gridPreviewSize") private var previewSize = PreviewSize.standard
  @AppStorage("tableScreenPreviews") private var showPreviews = false
  @State private var previews = ScreenPreviews()
  @Environment(\.scenePhase) private var scenePhase
  @State private var searchText = ""
  @State private var searchIsExpanded = false
  @State private var managementSheet: SimulatorManagementSheet?
  @State private var slimmingMode: SlimmingMode = .memory

  private let showSettings: (SettingsPage) -> Void

  init(mode: SlimmingMode = .memory, showSettings: @escaping (SettingsPage) -> Void = { _ in }) {
    self.showSettings = showSettings
    _slimmingMode = State(initialValue: mode)
  }

  private var filteredDevices: [SimulatorDevice] {
    guard !searchText.isEmpty else { return model.devices }
    return model.devices.filter {
      $0.name.localizedCaseInsensitiveContains(searchText)
        || $0.udid.localizedCaseInsensitiveContains(searchText)
        || $0.osVersion.localizedCaseInsensitiveContains(searchText)
    }
  }

  private var filteredUDIDs: Set<String> {
    Set(filteredDevices.map(\.udid))
  }

  private var singleSelectedDevice: SimulatorDevice? {
    let selected = model.selectedDevices
    return selected.count == 1 ? selected[0] : nil
  }

  @ViewBuilder
  private var powerButton: some View {
    let power = AppModel.PowerSelection(model.selectedDevices)
    if power.isMixed {
      Menu {
        Button("Boot (\(power.toBoot.count))") {
          Task { await model.bootSimulators(power.toBoot) }
        }.disabled(!model.operations.canReserve(power.toBoot))
        Button("Shut Down (\(power.toShutDown.count))") {
          Task { await model.shutdownSimulators(power.toShutDown) }
        }.disabled(!model.operations.canReserve(power.toShutDown))
      } label: {
        ToolbarActionLabel("Power", systemImage: "power").frame(minWidth: 70)
      }
      .help("Boot selected stopped simulators or shut down selected running simulators")
    } else {
      let shutdown = !power.toShutDown.isEmpty
      let targets = shutdown ? power.toShutDown : power.toBoot
      let title = shutdown ? "Shut Down" : "Boot"
      Button {
        Task {
          if shutdown {
            await model.shutdownSimulators(targets)
          } else {
            await model.bootSimulators(targets)
          }
        }
      } label: {
        ToolbarActionLabel(title, systemImage: "power").frame(minWidth: 70)
      }
      .disabled(!model.operations.canReserve(targets))
      .help(
        targets.isEmpty ? "Select a running or stopped simulator" : "\(title) (\(targets.count))")
    }
  }

  private var selectedCleanableDiskCategories: [DiskCleanupCategory] {
    model.diskCleanupCategories.filter {
      $0.canClean && model.selectedDiskCleanupCategoryIDs.contains($0.id)
    }
  }

  private var automaticDiskAnalysisID: String {
    guard slimmingMode == .disk else { return "memory" }
    return "disk:" + model.diskAnalysisRequestID
  }

  var body: some View {
    NavigationSplitView {
      ProfileSidebar(mode: $slimmingMode, showSettings: showSettings)
        .toolbar(removing: .sidebarToggle)
        .navigationSplitViewColumnWidth(min: 290, ideal: 320, max: 400)
    } detail: {
      VStack(spacing: 0) {
        SimulatorListHeader()
          .fixedSize(horizontal: false, vertical: true)
        Divider()
        if slimmingMode == .disk {
          DiskActionsBar {
            managementSheet = .diskCleanup(model.selectedDevices, selectedCleanableDiskCategories)
          }
          Divider()
        }
        selectionBar
        Divider()
        simulatorList
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        Divider()
        ActivityPanel()
      }
      .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
      .background(Color(nsColor: .windowBackgroundColor))
    }
    .onChange(of: model.requestsFullSlimAndClean) { _, requested in
      guard requested else { return }
      model.requestsFullSlimAndClean = false
      managementSheet = .fullSlimAndClean(model.selectedDevices)
    }
    .toolbar {
      ToolbarItem(placement: .navigation) {
        Button {
          managementSheet = .fullSlimAndClean(model.selectedDevices)
        } label: {
          ToolbarActionLabel("Full Slim & Clean", systemImage: "wand.and.stars")
            .labelStyle(.titleAndIcon)
            .fixedSize(horizontal: true, vertical: false)
            .frame(minWidth: 132)
        }
        .disabled(!model.canOperateOnSelection)
        .help("Choose service slimming and disk cleanup steps")
      }

      if slimmingMode == .memory {
        ToolbarItem(placement: .navigation) {
          Button {
            managementSheet = .slimmingRecommendation(model.selectedDevices)
          } label: {
            ToolbarActionLabel("Slim", systemImage: "minus.circle")
          }
          .disabled(!model.canOperateOnSelection)
          .help("Apply the selected service profile")
        }

        ToolbarItem(placement: .navigation) {
          Button {
            managementSheet = .servicePreview(model.selectedDevices, unslim: true)
          } label: {
            ToolbarActionLabel("Unslim", systemImage: "plus.circle")
          }
          .disabled(!model.canOperateOnSelection)
          .help("Restore all SwiftSimSlim-managed services")
        }
        ToolbarItem(placement: .navigation) {
          Menu {
            Button("Services Monitor…") {
              if let device = singleSelectedDevice { managementSheet = .servicesMonitor(device) }
            }.disabled(singleSelectedDevice?.isBooted != true || !model.canOperateOnSelection)
            Button("Preview Service Changes…") {
              managementSheet = .servicePreview(model.selectedDevices, unslim: false)
            }
            .disabled(!model.canOperateOnSelection)
            Button("Slim Without Booting…") {
              managementSheet = .offlinePreview(model.selectedDevices)
            }
            .disabled(
              !model.canOperateOnSelection || !model.selectedDevices.allSatisfy(\.canPrepareOffline)
            )
            if let device = singleSelectedDevice {
              SavedStateActions(device: device)
            }
          } label: {
            ToolbarActionLabel("Service State", systemImage: "slider.horizontal.3")
          }
        }
      } else {
        ToolbarItem(placement: .navigation) {
          Button {
            if let device = singleSelectedDevice {
              managementSheet = .appStorage(device)
            } else {
              managementSheet = .largeApps(model.selectedDevices)
            }
          } label: {
            ToolbarActionLabel(
              model.selectionCount > 1 ? "Large Apps" : "Apps & Data", systemImage: "app.badge")
          }
          .disabled(!model.canOperateOnSelection)
          .help("Inspect one simulator or review apps over 100 MB across selected simulators")
        }

      }

      ToolbarItemGroup(placement: .principal) {
        powerButton

        Button {
          managementSheet = .create
        } label: {
          ToolbarActionLabel("Create", systemImage: "plus")
        }
        .disabled(model.isBusy)
        .help("Create a simulator with an optional Maximum Slim profile")

        Button {
          guard let device = singleSelectedDevice else { return }
          managementSheet = .clone(device)
        } label: {
          ToolbarActionLabel("Clone", systemImage: "plus.square.on.square")
        }
        .disabled(singleSelectedDevice == nil || !model.canOperateOnSelection)
        .help("Clone for backup or general-purpose use")

        Button {
          guard let device = singleSelectedDevice else { return }
          managementSheet = .rename(device)
        } label: {
          ToolbarActionLabel("Rename", systemImage: "pencil")
        }
        .disabled(singleSelectedDevice == nil || !model.canOperateOnSelection)
        .help("Rename Simulator")

        Menu {
          Button("Erase Simulator…", systemImage: "eraser", role: .destructive) {
            managementSheet = .erase(model.selectedDevices)
          }
          Button("Delete Simulator…", systemImage: "trash", role: .destructive) {
            managementSheet = .delete(model.selectedDevices)
          }
        } label: {
          ToolbarActionLabel("More", systemImage: "ellipsis.circle")
        }
        .disabled(!model.canOperateOnSelection)
        .help("Erase or delete selected simulators")
      }

      ToolbarItemGroup(placement: .primaryAction) {
        Button {
          Task { await model.refresh() }
        } label: {
          ToolbarActionLabel("Refresh", systemImage: "arrow.clockwise")
        }
        .disabled(model.isRefreshing)
        .help("Refresh simulator status")

        Menu {
          Button("Select Visible") { model.select(filteredUDIDs) }
            .disabled(filteredDevices.isEmpty)
          Button("Clear Selection") { model.clearSelection() }
            .disabled(model.selectionCount == 0)
        } label: {
          ToolbarActionLabel("Selection", systemImage: "checklist")
        }
      }

      ToolbarItem(placement: .primaryAction) {
        CollapsibleToolbarSearch(
          text: $searchText,
          prompt: "Find a simulator",
          isExpanded: $searchIsExpanded
        )
      }
    }
    .sheet(item: $managementSheet) { sheet in
      managementSheetContent(for: sheet)
    }
    .fileExporter(
      isPresented: Binding(
        get: { model.serviceBackupExport != nil },
        set: { if !$0 { model.serviceBackupExport = nil } }),
      document: model.serviceBackupExport.map { ServiceBackupDocument(data: $0.data) },
      contentType: .json,
      defaultFilename:
        "SwiftSimSlim-\(model.serviceBackupExport?.udid ?? "simulator")-original-state"
    ) { result in
      if case .failure(let error) = result {
        model.presentedError = .init(message: error.localizedDescription)
      }
    }
    .alert(item: Binding(get: { model.presentedError }, set: { model.presentedError = $0 })) {
      error in
      Alert(
        title: Text("SwiftSimSlim couldn’t finish"),
        message: Text(error.message),
        dismissButton: .default(Text("OK"))
      )
    }
    .task(id: automaticDiskAnalysisID) {
      guard slimmingMode == .disk, model.selectionCount > 0 else { return }
      await model.analyzeDiskSelectionIfNeeded()
    }
  }

  private var selectionBar: some View {
    VStack(spacing: 10) {
      HStack(spacing: 12) {
        Button {
          if !filteredDevices.isEmpty && filteredUDIDs.isSubset(of: model.selectedUDIDs) {
            model.select(model.selectedUDIDs.subtracting(filteredUDIDs))
          } else {
            model.select(model.selectedUDIDs.union(filteredUDIDs))
          }
        } label: {
          Image(systemName: selectionAllImage)
            .font(.title3)
            .foregroundStyle(filteredDevices.isEmpty ? Color.secondary : Color.accentColor)
        }
        .buttonStyle(.plain)
        .disabled(filteredDevices.isEmpty)
        .help("Select or deselect all visible simulators")

        if model.selectionCount == 0 {
          Text(
            slimmingMode == .memory
              ? "Select simulators to change their service profile"
              : "Select simulators to review reclaimable disk data"
          )
          .foregroundStyle(.secondary)
        } else {
          Text("\(model.selectionCount) selected")
            .fontWeight(.semibold)
          if slimmingMode == .memory {
            Text("· profile will disable \(model.settings.disabled.count) services")
              .foregroundStyle(.secondary)
          } else if model.isAnalyzingDisk {
            Text("· analyzing disk usage…")
              .foregroundStyle(.secondary)
            ForEach(model.batches.filter { $0.isDiskAnalysis }) { progress in
              StopBatchButton(progress: progress)
            }
          } else if model.diskAnalysisCoversSelection {
            Text("· \(model.selectedDiskCleanupSizeText()) selected for cleanup")
              .foregroundStyle(.orange)
          } else {
            Text("· disk analysis pending")
              .foregroundStyle(.secondary)
          }
        }

        Spacer(minLength: 0)
        Toggle("Show Previews", isOn: $showPreviews)
          .toggleStyle(.checkbox)
          .fixedSize()
          .help("Show live previews in Table and Grid")
        PreviewSizePicker(size: $previewSize)
          .labelsHidden()
          .disabled(!showPreviews)
        Picker("Simulator layout", selection: $layout) {
          ForEach(SimulatorLayout.allCases, id: \.self) { option in
            Image(systemName: option == .table ? "list.bullet" : "square.grid.2x2")
              .accessibilityLabel(option.rawValue)
              .help(option.rawValue)
              .tag(option)
          }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(width: 60)
      }
      .controlSize(.regular)
      .lineLimit(1)

      ForEach(model.batches.filter { !$0.isDiskAnalysis }) { progress in
        VStack(spacing: 5) {
          ProgressView(value: progress.fraction)
            .progressViewStyle(.linear)
          HStack {
            Text(progress.action)
            Spacer()
            StopBatchButton(progress: progress)
            Text("\(progress.completed) of \(progress.total)")
              .monospacedDigit()
          }
          .font(.caption)
          .foregroundStyle(.secondary)
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
      }
    }
    .padding(.horizontal, 18)
    .padding(.vertical, 11)
    .background(.bar)
    .animation(.easeInOut(duration: 0.2), value: model.batches)
  }

  private var activePreviewSize: PreviewSize? { showPreviews ? previewSize : nil }

  private var capturesEnabled: Bool { showPreviews && scenePhase != .background }

  private var simulatorList: some View {
    Group {
      if model.isRefreshing && model.devices.isEmpty {
        ProgressView("Loading simulators…")
      } else if filteredDevices.isEmpty {
        ContentUnavailableView(
          searchText.isEmpty ? "No iOS Simulators" : "No Matches", systemImage: "iphone.slash",
          description: Text(
            searchText.isEmpty
              ? "Install an iOS Simulator runtime in Xcode."
              : "Try a different name, UDID, or iOS version."))
      } else if layout == .grid {
        ScrollView {
          LazyVGrid(
            columns: [
              GridItem(
                .adaptive(minimum: (activePreviewSize ?? .standard).minimumWidth), spacing: 12)
            ], spacing: 12
          ) {
            ForEach(filteredDevices) { device in
              SimulatorCard(
                device: device, diskCleanupCategories: selectedCleanableDiskCategories,
                managementSheet: $managementSheet, previewSize: activePreviewSize)
            }
          }
          .padding(12)
        }
      } else {
        simulatorTable
      }
    }
    .environment(previews)
    .backgroundPreferenceValue(ScreenBounds.self) { anchors in
      GeometryReader { geometry in
        let viewport = CGRect(origin: .zero, size: geometry.size)
        let screens = Set(
          anchors.keys.filter { key in
            anchors[key].map { viewport.intersects(geometry[$0]) } ?? false
          })
        let visible = capturesEnabled ? screens : []
        Color.clear.onChange(of: visible, initial: true) { _, new in
          previews.show(new, capture: model.screenThumbnail)
        }
      }
    }
    .task(id: capturesEnabled ? model.settings.previewSeconds : 0) {
      guard capturesEnabled else { return }
      while !Task.isCancelled {
        do { try await Task.sleep(for: .seconds(model.settings.previewSeconds)) } catch { return }
        previews.refresh(capture: model.screenThumbnail)
      }
    }
    .onDisappear { previews.show([], capture: model.screenThumbnail) }
  }

  private var simulatorTable: some View {
    GeometryReader { viewport in
      let columns =
        viewport.size.width >= SimulatorColumns.regular.minimumWidth
        ? SimulatorColumns.regular : .compact
      ScrollView(.horizontal) {
        VStack(spacing: 0) {
          tableHeader(columns)
          Divider()
          ScrollView {
            LazyVStack(spacing: 0) {
              ForEach(filteredDevices) { device in
                SimulatorRow(
                  device: device, diskCleanupCategories: selectedCleanableDiskCategories,
                  managementSheet: $managementSheet, previewSize: activePreviewSize,
                  columns: columns)
                Divider().padding(.leading, 48)
              }
            }
          }
        }
        .frame(
          width: max(viewport.size.width, columns.minimumWidth),
          height: viewport.size.height, alignment: .top)
      }
    }
  }

  private func tableHeader(_ columns: SimulatorColumns) -> some View {
    HStack(spacing: columns.spacing) {
      Color.clear.frame(width: columns.selection, height: 1)
      Text("SIMULATOR")
        .frame(minWidth: columns.simulator, maxWidth: .infinity, alignment: .leading)
      Text("RUNTIME").frame(width: columns.runtime, alignment: .leading)
      Text("BOOT").frame(width: columns.boot, alignment: .leading)
      Text("SERVICES").frame(width: columns.services, alignment: .leading)
      Text("DISK SIZE").frame(width: columns.disk, alignment: .leading)
      Text("RESIDENT RAM").frame(width: columns.ram, alignment: .leading)
        .help("Estimated physical memory resident across this simulator’s processes")
      Color.clear.frame(width: columns.menu, height: 1)
    }
    .font(.system(size: 10, weight: .semibold))
    .foregroundStyle(.secondary)
    .padding(.horizontal, columns.inset)
    .padding(.vertical, 8)
    .background(Color(nsColor: .controlBackgroundColor).opacity(0.65))
  }

  private var selectionAllImage: String {
    if !filteredDevices.isEmpty && filteredUDIDs.isSubset(of: model.selectedUDIDs) {
      return "checkmark.square.fill"
    }
    if !filteredUDIDs.intersection(model.selectedUDIDs).isEmpty {
      return "minus.square.fill"
    }
    return "square"
  }

  @ViewBuilder
  private func managementSheetContent(for sheet: SimulatorManagementSheet) -> some View {
    switch sheet {
    case .create:
      CreateSimulatorSheet { searchText = "" }
    case .offlinePreview(let devices):
      ServiceSafetyView(devices: devices, withoutBoot: true)
    case .fullSlimAndClean(let devices):
      FullSlimCleanupSheet(devices: devices)
    case .servicesMonitor(let device):
      ServicesMonitorView(device: device)
    case .largeApps(let devices):
      LargeAppsView(devices: devices)
    case .appStorage(let device):
      AppStorageView(device: device)
    case .servicePreview(let devices, let unslim):
      ServiceSafetyView(devices: devices, unslim: unslim)
    case .clone(let device):
      SimulatorNameSheet(
        title: "Clone Simulator",
        actionTitle: "Clone Simulator",
        systemImage: "plus.square.on.square",
        explanation:
          "The clone copies the source simulator’s apps, data, settings, and current SwiftSimSlim service profile. SwiftSimSlim rebases simulator-local links, rebuilds generated app registrations, and audits the running clone for open paths into the source. SwiftSimSlim may briefly boot a shutdown source to read its profile, or briefly shut down a booted source to make the copy. The source returns to its original boot state, and the clone finishes shutdown.",
        initialName: "\(device.name) Copy",
        device: device
      ) { name in
        Task { await model.cloneSimulator(device, named: name) }
      }

    case .slimmingRecommendation(let devices):
      SlimmingRecommendationSheet(devices: devices) { device in
        presentAfterSheetDismissal(.clone(device))
      } onContinue: {
        presentAfterSheetDismissal(.servicePreview(devices, unslim: false))
      }

    case .rename(let device):
      SimulatorNameSheet(
        title: "Rename Simulator",
        actionTitle: "Rename Simulator",
        systemImage: "pencil",
        explanation:
          "Renaming changes only the simulator’s display name. Its apps, data, runtime, and service profile stay the same.",
        initialName: device.name,
        device: device
      ) { name in
        Task { await model.renameSimulator(device, to: name) }
      }

    case .erase(let devices):
      SimulatorDestructiveSheet(action: .erase, devices: devices) {
        Task { await model.eraseSimulators(devices) }
      }

    case .delete(let devices):
      SimulatorDestructiveSheet(action: .delete, devices: devices) {
        Task { await model.deleteSimulators(devices) }
      }

    case .diskCleanup(let devices, let categories):
      DiskCleanupConfirmationSheet(devices: devices, categories: categories) { device in
        presentAfterSheetDismissal(.clone(device))
      } onConfirm: { categoryIDs in
        Task { await model.cleanDisk(devices, categoryIDs: categoryIDs) }
      }
    }
  }

  private func presentAfterSheetDismissal(_ sheet: SimulatorManagementSheet) {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
      managementSheet = sheet
    }
  }
}

private struct SimulatorListHeader: View {
  @Environment(AppModel.self) private var model
  var body: some View {
    HStack(spacing: 18) {
      VStack(alignment: .leading, spacing: 4) {
        Text("Installed Simulators")
          .font(.system(size: 27, weight: .bold, design: .rounded))
        Text(lastUpdatedText)
          .font(.subheadline)
          .foregroundStyle(.secondary)
      }

      Spacer()

      MetricPill(value: "\(model.devices.count)", label: "Installed", color: .blue)
      MetricPill(value: "\(model.bootedCount)", label: "Booted", color: .orange)
      MetricPill(value: "\(model.selectionCount)", label: "Selected", color: .purple)
    }
    .padding(.horizontal, 20)
    .padding(.vertical, 15)
  }

  private var lastUpdatedText: String {
    guard let date = model.lastUpdated else { return "Loading simulator status…" }
    return "Updated \(date.formatted(date: .omitted, time: .shortened))"
  }

}

#if DEBUG
  #Preview("Disk selection layout") {
    ContentView(mode: .disk)
      .environment(
        AppModel.preview(
          diskPlan: .init(
            udid: "00000000-0000-0000-0000-000000000001", totalBytes: 620_000_000,
            cleanableBytes: 0, categories: [], storage: []))
      )
      .frame(width: 1260, height: 820)
  }

  #Preview("Simulator management") {
    ContentView()
      .environment(AppModel.preview())
      .frame(width: 1500, height: 900)
  }
#endif

struct StopBatchButton: View {
  @Environment(AppModel.self) private var model
  let progress: BatchProgress

  var body: some View {
    Button {
      model.stopBatch(progress.id)
    } label: {
      Label(progress.stopping ? "Stopping…" : "Stop", systemImage: "stop.fill")
        .fontWeight(.bold)
        .fixedSize()
    }
    .buttonStyle(.borderedProminent)
    .controlSize(.small)
    .tint(.red)
    .disabled(progress.stopping || progress.completed == progress.total)
    .help("Stop this batch, including queued simulators. Completed changes remain.")
    .accessibilityIdentifier("stop-batch")
  }
}
