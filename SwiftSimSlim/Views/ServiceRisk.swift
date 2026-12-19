import SwiftUI

/// Impact of disabling a service on a typical UI test run.
enum ServiceRisk: String {
  case high = "High risk"
  case medium = "Medium risk"
  case low = "Low risk"

  var color: Color {
    switch self {
    case .high: .red
    case .medium: .blue
    case .low: .green
    }
  }

  var symbol: String {
    switch self {
    case .high: "exclamationmark.triangle.fill"
    case .medium: "exclamationmark.circle.fill"
    case .low: "checkmark.circle.fill"
    }
  }

  var badge: some View {
    Label(rawValue, systemImage: symbol)
      .font(.caption.weight(.medium))
      .foregroundStyle(color)
      .fixedSize()
  }
}

extension SlimCategory {
  var risk: ServiceRisk {
    switch id {
    case "siri", "search", "telemetry", "mdm": .low
    default: .medium
    }
  }
}

struct BackgroundTransferWarning: View {
  var body: some View {
    Label {
      Text("This profile disables background transfers. Pending uploads and downloads may stop.")
        .fixedSize(horizontal: false, vertical: true)
    } icon: {
      Image(systemName: ServiceRisk.medium.symbol).foregroundStyle(ServiceRisk.medium.color)
    }
    .font(.callout)
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

extension ServiceCatalog.HighRisk {
  var title: String {
    switch self {
    case .testing: "UI Testing"
    case .voiceOver: "VoiceOver"
    case .accessibility: "Accessibility UI"
    case .remote: "Remote Accessibility"
    }
  }

  var impact: String {
    switch self {
    case .testing: "Turning this off can prevent Xcode from starting tests."
    case .voiceOver: "Turning this off can interrupt screen reader testing."
    case .accessibility: "Accessibility controls may stop responding."
    case .remote: "Test tools may lose access to UI elements."
    }
  }
}

struct HighRiskSummary: View {
  let disabled: Set<String>

  var body: some View {
    let names = ServiceCatalog.HighRisk.allCases.filter { disabled.contains($0.rawValue) }
    if names.isEmpty {
      Label("UI testing and accessibility enabled in profile", systemImage: "checkmark.circle")
        .foregroundStyle(.secondary)
    } else {
      Label(
        "High risk · Will disable \(names.map(\.title).joined(separator: ", ")). Tests or accessibility features may stop working.",
        systemImage: ServiceRisk.high.symbol
      )
      .foregroundStyle(ServiceRisk.high.color)
      .fixedSize(horizontal: false, vertical: true)
    }
  }
}

struct ServiceStateBadge: View {
  let isOn: Bool

  var body: some View {
    let color: Color = isOn ? .green : .red
    Text(isOn ? "On" : "Off").font(.callout.bold())
      .frame(width: 36)
      .padding(.vertical, 2)
      .foregroundStyle(color)
      .background(color.opacity(0.12), in: Capsule())
  }
}

struct ServiceProfileGuide: View {
  let hint: String

  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      row(isOn: true, detail: "Allows the service to run.")
      row(isOn: false, detail: "Disables the service when you apply the profile.")
      Text(hint).font(.callout).foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func row(isOn: Bool, detail: String) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 7) {
      ServiceStateBadge(isOn: isOn)
      Text("–").foregroundStyle(.secondary).accessibilityHidden(true)
      Text(detail).fixedSize(horizontal: false, vertical: true)
    }
    .accessibilityElement(children: .combine)
  }
}
