import SwiftUI

enum SimulatorLayout: String, CaseIterable {
  case table = "Table"
  case grid = "Grid"
}

enum GridPreviewSize: String, CaseIterable {
  case standard = "1×"
  case large = "2×"

  var minimumWidth: CGFloat { self == .large ? 276 : 180 }
  var height: CGFloat { self == .large ? 368 : 184 }
}

struct SimulatorColumns {
  let selection: CGFloat = 26
  let simulator: CGFloat
  let runtime: CGFloat
  let boot: CGFloat
  let services: CGFloat
  let disk: CGFloat
  let ram: CGFloat
  let menu: CGFloat = 26
  let spacing: CGFloat
  let inset: CGFloat

  static let compact = Self(
    simulator: 143, runtime: 57, boot: 76, services: 119, disk: 70,
    ram: 80, spacing: 7, inset: 12)
  static let regular = Self(
    simulator: 165, runtime: 74, boot: 86, services: 150, disk: 92,
    ram: 90, spacing: 10, inset: 16)

  var minimumWidth: CGFloat {
    selection + simulator + runtime + boot + services + disk + ram + menu + 7 * spacing + 2 * inset
  }
}

struct ScreenBounds: PreferenceKey {
  static let defaultValue: [SimulatorScreen: Anchor<CGRect>] = [:]
  static func reduce(
    value: inout [SimulatorScreen: Anchor<CGRect>],
    nextValue: () -> [SimulatorScreen: Anchor<CGRect>]
  ) {
    value.merge(nextValue()) { _, new in new }
  }
}

struct ScreenThumbnail: View {
  @Environment(ScreenPreviews.self) private var previews
  let device: SimulatorDevice
  var compact = false
  var large = false

  private var screen: SimulatorScreen? {
    guard device.isBooted, let set = device.deviceSet else { return nil }
    return SimulatorScreen(udid: device.udid, deviceSet: set, large: large)
  }

  var body: some View {
    ZStack {
      Color.secondary.opacity(0.09)
      if let screen, let image = previews.images[screen] {
        Image(decorative: image, scale: 1)
          .resizable().scaledToFit()
      } else {
        let missing = screen.map { previews.unavailable.contains($0) } ?? false
        VStack(spacing: 6) {
          Image(systemName: device.isBooted ? "display" : "power")
          if !compact {
            Text(
              device.isBooted
                ? (missing ? "Preview unavailable" : "Waiting for screen…") : "Shutdown"
            )
            .font(.caption)
          }
        }
        .foregroundStyle(.secondary)
      }
    }
    .clipShape(RoundedRectangle(cornerRadius: compact ? 4 : 8))
    .anchorPreference(key: ScreenBounds.self, value: .bounds) { bounds in
      screen.map { [$0: bounds] } ?? [:]
    }
    .accessibilityLabel("Screen preview for \(device.name)")
  }
}

struct SimulatorCard: View {
  @Environment(AppModel.self) private var model
  let device: SimulatorDevice
  let diskCleanupCategories: [DiskCleanupCategory]
  @Binding var managementSheet: SimulatorManagementSheet?
  let size: GridPreviewSize

  var body: some View {
    Button {
      model.toggleSelection(device.udid)
    } label: {
      VStack(alignment: .leading, spacing: 7) {
        ScreenThumbnail(device: device, large: size == .large)
          .frame(height: size.height)
        HStack {
          Text(device.name).font(.headline).lineLimit(1).help(device.name)
          Spacer()
          Image(
            systemName: model.selectedUDIDs.contains(device.udid)
              ? "checkmark.square.fill" : "square"
          )
          .foregroundStyle(Color.accentColor)
        }
        HStack {
          Text("iOS \(device.osVersion)").lineLimit(1)
          Spacer()
          BootStateView(isBooted: device.isBooted)
        }
        ServiceStateView(
          state: model.slimState(for: device), isCached: model.stateIsCached(for: device),
          operation: model.activeOperations[device.udid])
      }
      .padding(10)
      .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10))
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("card-\(device.udid)")
    .contextMenu {
      SimulatorActions(
        device: device, diskCleanupCategories: diskCleanupCategories,
        managementSheet: $managementSheet)
    }
  }
}
