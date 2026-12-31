import SwiftUI

enum SettingsPage: String, CaseIterable, Identifiable {
  case general = "General"
  case memory = "Memory"
  case disk = "Disk Cleanup"
  case compatibility = "Compatibility"
  case automation = "Automation"
  case appearance = "Appearance"
  case about = "About"

  var id: Self { self }
  var symbol: String {
    switch self {
    case .general: "gearshape"
    case .memory: "memorychip"
    case .disk: "internaldrive"
    case .compatibility: "checkmark.shield"
    case .automation: "timer"
    case .appearance: "paintpalette"
    case .about: "info.circle"
    }
  }
}

struct SettingsPageView: View {
  let page: SettingsPage
  let navigate: (SettingsPage) -> Void
  @Environment(AppModel.self) private var model
  @AppStorage("simulatorLayout") private var layout = SimulatorLayout.table
  @AppStorage("gridPreviewSize") private var previewSize = PreviewSize.standard
  @AppStorage("tableScreenPreviews") private var showPreviews = false
  @State private var confirmingReset = false

  var body: some View {
    Group {
      switch page {
      case .general: general
      case .memory: MemorySettingsView()
      case .disk: disk
      case .compatibility: compatibility
      case .automation: automation
      case .appearance: appearance
      case .about: about
      }
    }
    .formStyle(.grouped)
    .toggleStyle(.switch)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private var general: some View {
    @Bindable var model = model
    return Form {
      Section("Optimization") {
        LabeledContent(
          "Service profile", value: model.settings.isMaximumSlim ? "Maximum Slim" : "Custom")
        Button {
          navigate(.memory)
        } label: {
          LabeledContent(
            "Optional services to disable",
            value: "\(model.disabledDaemonCount) of \(ServiceCatalog.slimmable.count)")
        }.buttonStyle(.link)
        Button {
          navigate(.disk)
        } label: {
          LabeledContent(
            "Cleanup categories",
            value: "\(model.settings.cleanup.count) of \(OptimizationSettings.cleanable.count)")
        }.buttonStyle(.link)
        HighRiskSummary(disabled: model.settings.disabled)
      }
      Section("Simulator operations") {
        Picker(selection: $model.settings.parallelOperations) {
          ForEach(OptimizationSettings.parallelRange, id: \.self) { count in
            Text("\(count)").tag(count)
          }
        } label: {
          description(
            "Parallel Operations",
            "Limit how many simulators can boot, slim or clean at once. A lower limit lets running tasks finish. Rename and Shut Down are exempt."
          )
        }
        .pickerStyle(.menu)
        Toggle(isOn: $model.settings.preserveBootState) {
          description(
            "Preserve boot state",
            "Return stopped simulators to shutdown after applying a profile. Reopen previously running simulators after cleanup."
          )
        }
      }
      Section {
        Button("Restore Defaults…", role: .destructive) { confirmingReset = true }
          .confirmationDialog("Restore default settings?", isPresented: $confirmingReset) {
            Button("Restore Defaults", role: .destructive) {
              model.settings = OptimizationSettings()
              layout = .table
              previewSize = .standard
              showPreviews = false
            }
            Button("Cancel", role: .cancel) {}
          } message: {
            Text(
              "Reset the profile to Maximum Slim, select all cleanup categories and restore automation defaults and appearance. Per-device idle choices and saved backups stay intact."
            )
          }
      } footer: {
        Text(
          "Profile and cleanup choices are saved automatically. They take effect when you confirm a new operation."
        )
      }
    }
  }

  private var disk: some View {
    Form {
      Section {
        HStack {
          Text("\(model.settings.cleanup.count) selected for cleanup")
          Spacer()
          Button("Routine Only") {
            model.settings.cleanup = Set(
              DiskStore.categories.filter { $0.canClean && $0.defaultSelected }.map(\.id))
          }
          Button("Select All") { model.settings.cleanup = OptimizationSettings.cleanable }
        }
      } footer: {
        Text(
          "Clean Disk and Full Slim & Clean start with this selection. Neither command removes installed apps, documents, photos or app preferences."
        )
      }
      ForEach([true, false], id: \.self) { routine in
        Section(routine ? "Routine cleanup" : "Optional cleanup") {
          ForEach(DiskStore.categories.filter { $0.canClean && $0.defaultSelected == routine }) {
            category in
            Toggle(
              isOn: Binding(
                get: { model.settings.cleanup.contains(category.id) },
                set: { model.setDiskCleanupCategory(category, selected: $0) }
              )
            ) {
              VStack(alignment: .leading, spacing: 4) {
                HStack {
                  Text(category.name).fontWeight(.medium)
                  if !routine {
                    Text(category.risk).font(.caption.weight(.medium)).foregroundStyle(.orange)
                  }
                }
                Text(category.downside)
                  .font(.callout).foregroundStyle(.secondary)
                  .fixedSize(horizontal: false, vertical: true)
              }.padding(.vertical, 2)
            }
            .help(category.description + " " + category.recovery)
            .accessibilityHint(category.description + " " + category.recovery)
            .accessibilityIdentifier("cleanup-" + category.id)
          }
        }
      }
    }
  }

  private var compatibility: some View {
    VStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 8) {
        Text("Service profile").font(.headline)
        ServiceProfileGuide(hint: "Check Services Monitor for the current simulator state.")
      }
      .padding(.horizontal, 20).padding(.top, 12)
      .fixedSize(horizontal: false, vertical: true)
      Form {
        Section {
          ForEach(ServiceCatalog.HighRisk.allCases, id: \.self) { service in
            serviceSwitch(
              service.title, service.impact, risk: .high,
              enabled: Binding(
                get: { !model.settings.disabledHighRisk.contains(service) },
                set: { enabled in
                  if enabled {
                    model.settings.disabledHighRisk.remove(service)
                  } else {
                    model.settings.disabledHighRisk.insert(service)
                  }
                })
            )
            .help(service.rawValue)
            .accessibilityIdentifier("keep-" + service.rawValue)
          }
        } header: {
          riskHeading(.high) {
            HStack(spacing: 4) {
              Text("Recommended")
              ServiceStateBadge(isOn: true)
              Text("for UI tests and accessibility")
            }
            .accessibilityElement(children: .combine)
          }
        }
        Section {
          feature(
            "Background Downloads",
            "Keep uploads and downloads running while your app is suspended.",
            labels: [ServiceCatalog.backgroundTransfers]
          )
          .accessibilityIdentifier("keep-background-transfers")
          feature(
            "Push Notifications", "Receive remote notifications during tests.",
            labels: OptimizationSettings.push)
          feature(
            "In-App Purchases", "Use StoreKit, the App Store and related accounts.",
            labels: OptimizationSettings.purchases)
          feature(
            "New Voice Downloads",
            "Download additional voices. iOS may also fetch other system assets.",
            labels: ["com.apple.mobileassetd"])
          ForEach(model.categories.filter { ["widgets", "icloud"].contains($0.id) }) { category in
            categorySwitch(category)
          }
        } header: {
          riskHeading(.medium) { Text("Keep if your app uses these features") }
        }
        Section {
          ForEach(model.categories.filter { $0.risk == .low }) { category in
            categorySwitch(category)
          }
        } header: {
          riskHeading(.low) { Text("Usually optional for UI tests") }
        }
      }
    }
  }

  private func riskHeading(_ risk: ServiceRisk, @ViewBuilder detail: () -> some View) -> some View {
    HStack(spacing: 10) {
      Label(risk.rawValue, systemImage: risk.symbol).foregroundStyle(risk.color)
      detail().font(.callout).foregroundStyle(.secondary)
    }
  }

  private func serviceSwitch(
    _ title: String, _ detail: String, risk: ServiceRisk, enabled: Binding<Bool>
  ) -> some View {
    Toggle(isOn: enabled) {
      HStack(alignment: .firstTextBaseline) {
        VStack(alignment: .leading, spacing: 3) {
          Text(title).fontWeight(.medium).foregroundStyle(risk == .high ? risk.color : .primary)
          Text(detail).font(.callout).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        Spacer(minLength: 8)
        Text(enabled.wrappedValue ? "On" : "Off")
          .font(.callout.weight(.medium))
          .foregroundStyle(enabled.wrappedValue ? Color.green : Color.red)
          .frame(width: 28, alignment: .trailing)
          .accessibilityHidden(true)
      }
    }
    .tint(.green)
  }

  private func categorySwitch(_ category: SlimCategory) -> some View {
    serviceSwitch(
      category.name, category.description, risk: category.risk,
      enabled: Binding(
        get: { model.categoryIsKept(category) },
        set: { model.setCategory(category, keptEnabled: $0) }))
  }

  private func feature(_ title: String, _ detail: String, labels: Set<String>) -> some View {
    serviceSwitch(
      title, detail, risk: .medium,
      enabled: Binding(
        get: { labels.isSubset(of: model.effectiveKeptLabels) },
        set: { model.settings.setLabels(labels, keep: $0) }))
  }

  private var automation: some View {
    @Bindable var model = model
    return Form {
      Section("Full Slim & Clean") {
        Toggle(isOn: $model.settings.stopIdleByDefault) {
          description(
            "Stop Idle Services by default",
            "Preselect idle checks for new devices. Existing per-device choices take priority.")
        }
        Picker("Minimum idle time", selection: $model.settings.idleSeconds) {
          ForEach(OptimizationSettings.idleDelays, id: \.self) { seconds in
            Text("\(seconds) seconds").tag(seconds)
          }
        }
      }
      Section {
        Label("Requires Maximum Slim and a running SwiftSimSlim session.", systemImage: "timer")
        Text(
          "Only disabled optional services are eligible. Checks run every 15 seconds and pause when a third-party app is detected. Change monitoring for individual simulators under Memory Use."
        )
        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }
    }
  }

  private var appearance: some View {
    @Bindable var model = model
    return Form {
      Section("Simulator list") {
        Picker("Layout", selection: $layout) {
          ForEach(SimulatorLayout.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }.pickerStyle(.segmented)
        Toggle("Show previews", isOn: $showPreviews)
        LabeledContent("Preview size") {
          PreviewSizePicker(size: $previewSize)
            .labelsHidden()
            .disabled(!showPreviews)
        }
      }
      Section {
        Picker("Refresh previews every", selection: $model.settings.previewSeconds) {
          ForEach(OptimizationSettings.previewIntervals, id: \.self) {
            Text("\($0) seconds").tag($0)
          }
        }
      } footer: {
        Text(
          "Table and Grid share the same preview settings. Only visible running simulators are captured. Turn off previews or increase the interval to reduce CPU use."
        )
      }
    }
  }

  private var about: some View {
    Form {
      Section {
        HStack(spacing: 14) {
          Image(nsImage: NSApplication.shared.applicationIconImage).resizable().frame(
            width: 64, height: 64)
          VStack(alignment: .leading) {
            Text("SwiftSimSlim").font(.title2.bold())
            Text(
              "Version "
                + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
                  ?? "Unknown")
            )
            .foregroundStyle(.secondary)
          }
        }
        Link(
          "GitHub",
          destination: URL(string: "https://github.com/Anywhere-Music-Player/SwiftSimSlim")!)
        Link(
          "Releases",
          destination: URL(
            string: "https://github.com/Anywhere-Music-Player/SwiftSimSlim/releases")!)
        Link(
          "Based on simslim by Interlap · MIT",
          destination: URL(string: "https://github.com/MobAI-App/simslim")!)
      }
    }
  }

  private func description(_ title: String, _ detail: String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(title)
      Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(
        horizontal: false, vertical: true)
    }.padding(.vertical, 3)
  }
}
