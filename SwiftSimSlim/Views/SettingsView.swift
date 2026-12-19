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

struct SettingsView: View {
  @Environment(AppModel.self) private var model
  @AppStorage("simulatorLayout") private var layout = SimulatorLayout.table
  @AppStorage("gridPreviewSize") private var gridSize = GridPreviewSize.standard
  @AppStorage("tableScreenPreviews") private var tablePreviews = false
  @State private var confirmingReset = false

  var body: some View {
    NavigationSplitView {
      List(
        SettingsPage.allCases,
        selection: Binding(
          get: { Optional(model.settingsPage) },
          set: { if let page = $0 { model.settingsPage = page } }
        )
      ) { page in
        Label(page.rawValue, systemImage: page.symbol)
          .padding(.vertical, 4)
          .tag(page)
          .accessibilityIdentifier("settings-" + page.rawValue)
      }
      .listStyle(.sidebar)
      .navigationSplitViewColumnWidth(min: 180, ideal: 190, max: 220)
      .toolbar(removing: .sidebarToggle)
    } detail: {
      Group {
        switch model.settingsPage {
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
      .navigationTitle(model.settingsPage.rawValue)
    }
    .frame(minWidth: 860, idealWidth: 960, minHeight: 560, idealHeight: 680)
  }

  private var general: some View {
    @Bindable var model = model
    return Form {
      Section("Optimization") {
        LabeledContent(
          "Service profile", value: model.effectiveKeptLabels.isEmpty ? "Maximum Slim" : "Custom")
        Button {
          model.settingsPage = .memory
        } label: {
          LabeledContent(
            "Optional services to disable",
            value: "\(model.disabledDaemonCount) of \(ServiceCatalog.slimmable.count)")
        }.buttonStyle(.link)
        Button {
          model.settingsPage = .disk
        } label: {
          LabeledContent(
            "Cleanup categories",
            value: "\(model.settings.cleanup.count) of \(OptimizationSettings.cleanable.count)")
        }.buttonStyle(.link)
        Label(
          "Accessibility, UI testing and voice resources are protected.", systemImage: "lock.shield"
        )
        .foregroundStyle(.secondary)
      }
      Section("Simulator state") {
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
              gridSize = .standard
              tablePreviews = false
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
                Text(category.name).fontWeight(.medium)
                Text(category.risk).font(.caption.weight(.semibold))
                  .foregroundStyle(routine ? Color.secondary : Color.orange)
                Text(category.description + " " + category.downside + " " + category.recovery)
                  .font(.callout).foregroundStyle(.secondary).fixedSize(
                    horizontal: false, vertical: true)
              }.padding(.vertical, 4)
            }.accessibilityIdentifier("cleanup-" + category.id)
          }
        }
      }
    }
  }

  private var compatibility: some View {
    Form {
      Section("Always protected") {
        protected(
          "Accessibility & VoiceOver",
          "Keeps the accessibility interface, system voices and accessibility voice assets available."
        )
        protected(
          "UI testing",
          "SwiftSimSlim leaves testmanagerd and AccessibilityUIServer alone during slimming and idle checks."
        )
        protected(
          "Background downloads",
          "SwiftSimSlim never disables the system download service (nsurlsessiond).")
      }
      Section {
        feature(
          "Push notifications", "Keep the push service for remote notifications.",
          labels: OptimizationSettings.push)
        feature(
          "In-app purchases", "Keep StoreKit, App Store and related account services.",
          labels: OptimizationSettings.purchases)
        feature(
          "New voice downloads",
          "Keep the system asset downloader for additional voices. iOS may download other assets too.",
          labels: ["com.apple.mobileassetd"])
        ForEach(model.categories.filter { ["widgets", "icloud"].contains($0.id) }) { category in
          Toggle(
            isOn: Binding(
              get: { model.categoryIsKept(category) },
              set: { model.setCategory(category, keptEnabled: $0) }
            )
          ) {
            description(
              category.id == "widgets" ? "Widgets & Live Activities" : "iCloud & CloudKit",
              category.description)
          }
        }
      } header: {
        Text("Keep for your app")
      } footer: {
        Text(
          "These switches update the same services as Memory. Enable the features your tests exercise before applying the profile. Reapply the profile after changing these settings."
        )
      }
    }
  }

  private func feature(_ title: String, _ detail: String, labels: Set<String>) -> some View {
    Toggle(
      isOn: Binding(
        get: { labels.isSubset(of: model.effectiveKeptLabels) },
        set: { model.settings.setLabels(labels, keep: $0) }
      )
    ) { description(title, detail) }
  }

  private func protected(_ title: String, _ detail: String) -> some View {
    HStack {
      description(title, detail)
      Spacer()
      Label("Protected", systemImage: "lock.fill").foregroundStyle(.blue).fixedSize()
    }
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
        Toggle("Show previews in the table", isOn: $tablePreviews)
        Picker("Grid preview size", selection: $gridSize) {
          ForEach(GridPreviewSize.allCases, id: \.self) { Text($0.rawValue).tag($0) }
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
          "Only visible running simulators are captured. Turn off table previews or increase the interval to reduce CPU use."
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
