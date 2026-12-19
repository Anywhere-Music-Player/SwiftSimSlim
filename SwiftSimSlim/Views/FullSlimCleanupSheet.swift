import SwiftUI

struct FullSlimCleanupSheet: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var reopen = true
  @State private var applyFullSlim = true
  @State private var stopIdle = true
  @State private var categories: Set<String> = []
  @State private var disabled: Set<String> = []
  @State private var loaded = false
  let devices: [SimulatorDevice]

  var body: some View {
    if #available(macOS 15, *) {
      content.presentationSizing(.fitted)
    } else {
      content
    }
  }

  private var content: some View {
    VStack(alignment: .leading, spacing: 16) {
      Label("Full Slim & Clean", systemImage: "wand.and.stars")
        .font(.title2.bold())
      Text(
        "Choose what to optimize on \(devices.count) selected simulator\(devices.count == 1 ? "" : "s")."
      )
      .fixedSize(horizontal: false, vertical: true)
      ScrollView {
        VStack(alignment: .leading, spacing: 10) {
          ForEach(devices) { device in
            Text(device.name).fontWeight(.semibold)
          }
          Divider()
          Toggle(
            "Apply profile · disable \(disabled.count) services",
            isOn: $applyFullSlim
          )
          .accessibilityIdentifier("full-slim-services")
          if applyFullSlim && !disabled.isDisjoint(with: ServiceCatalog.highRisk) {
            HighRiskSummary(disabled: disabled).padding(.leading, 18)
          }
          if applyFullSlim && disabled.contains(ServiceCatalog.backgroundTransfers) {
            BackgroundTransferWarning().padding(.leading, 18)
          }
          if applyFullSlim && !disabled.isSuperset(of: ServiceCatalog.slimmable) {
            let kept = ServiceCatalog.slimmable.subtracting(disabled).sorted()
            DisclosureGroup("Keep \(kept.count) optional services") {
              ForEach(kept, id: \.self) { label in
                Text(label).font(.caption.monospaced()).frame(
                  maxWidth: .infinity, alignment: .leading)
              }
            }
            Text("Automatic stops require Maximum Slim.")
              .font(.caption).foregroundStyle(.secondary)
          } else if applyFullSlim {
            VStack(alignment: .leading, spacing: 4) {
              Toggle("Stop Idle Services", isOn: $stopIdle)
                .accessibilityIdentifier("full-slim-idle")
              Text(
                "While SwiftSimSlim is open, stop disabled services that appear idle for \(model.settings.idleSeconds) seconds."
              )
              .font(.caption).foregroundStyle(.secondary).fixedSize(
                horizontal: false, vertical: true)
            }
            .padding(.leading, 18)
          }
          ForEach(DiskStore.categories.filter(\.canClean)) { category in
            Toggle(
              category.name,
              isOn: Binding(
                get: { categories.contains(category.id) },
                set: { selected in
                  if selected {
                    categories.insert(category.id)
                  } else {
                    categories.remove(category.id)
                  }
                })
            )
            .accessibilityIdentifier("full-slim-category-" + category.id)
          }
        }
        .toggleStyle(.checkbox)
        .controlSize(.small)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
      }
      .frame(minHeight: 120, idealHeight: 280, maxHeight: .infinity)
      .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
      Text(
        "Apps, documents, photos, and app settings are kept. Only checked categories are permanently cleaned. Downloads can return. Cleaning intelligence history resets personalization permanently."
      )
      .font(.callout)
      .foregroundStyle(.secondary)
      .fixedSize(horizontal: false, vertical: true)
      Text(
        "Simulators shut down for cleanup. Changes here apply only to this run."
      )
      .font(.caption)
      .foregroundStyle(.secondary)
      .fixedSize(horizontal: false, vertical: true)
      Toggle("Reopen previously booted simulators", isOn: $reopen)
        .toggleStyle(.checkbox)
        .controlSize(.small)
      HStack {
        Spacer()
        Button("Cancel", role: .cancel) { dismiss() }
          .keyboardShortcut(.cancelAction)
        Button("Full Slim & Clean", role: .destructive) {
          let restoreBoot = reopen
          let profile = applyFullSlim ? disabled : nil
          let monitor = stopIdle
          let selected = categories
          dismiss()
          Task {
            await model.fullSlimAndClean(
              devices, preserveBootState: restoreBoot, disabledServices: profile,
              categories: selected,
              stopIdle: monitor)
          }
        }
        .buttonStyle(.borderedProminent)
        .tint(.red)
        .fontWeight(.bold)
        .disabled(
          !loaded || (!applyFullSlim && categories.isEmpty) || !model.operations.canReserve(devices)
        )
      }
    }
    .onAppear {
      guard !loaded else { return }
      categories = model.settings.cleanup
      reopen = model.preserveBootState
      disabled = model.settings.disabled
      stopIdle = devices.allSatisfy { model.prefersIdleMonitoring($0) }
      loaded = true
    }
    .padding(24)
    .frame(
      minWidth: 480, idealWidth: 620, maxWidth: .infinity,
      minHeight: 480, idealHeight: 660, maxHeight: .infinity
    )
  }
}

#if DEBUG
  #Preview("Full Slim & Clean") {
    let model = AppModel.preview(
      diskPlan: .init(
        udid: "00000000-0000-0000-0000-000000000001", totalBytes: 0, cleanableBytes: 0,
        categories: [], storage: []))
    FullSlimCleanupSheet(devices: Array(model.devices.prefix(1))).environment(model)
  }
#endif
