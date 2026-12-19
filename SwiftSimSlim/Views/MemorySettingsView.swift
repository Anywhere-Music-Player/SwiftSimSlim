import AppKit
import SwiftUI

struct MemorySettingsView: View {
  @Environment(AppModel.self) private var model
  @State private var serviceSearchText = ""
  @State private var profileError: String?
  @State private var reset = false

  private var sortedMemoryCategories: [SlimCategory] {
    model.categories.sorted {
      if $0.approxMemoryMB == $1.approxMemoryMB {
        return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
      }
      return $0.approxMemoryMB > $1.approxMemoryMB
    }
  }

  private var filteredMemoryCategories: [SlimCategory] {
    let query = serviceSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !query.isEmpty else { return sortedMemoryCategories }
    return sortedMemoryCategories.filter { category in
      category.name.localizedCaseInsensitiveContains(query)
        || category.description.localizedCaseInsensitiveContains(query)
        || category.downside.localizedCaseInsensitiveContains(query)
        || category.labels.contains {
          $0.localizedCaseInsensitiveContains(query)
        }
        || category.labels.contains {
          category.serviceDescription(for: $0).localizedCaseInsensitiveContains(query)
        }
        || category.alwaysEnabledServices.contains {
          $0.label.localizedCaseInsensitiveContains(query)
            || $0.reason.localizedCaseInsensitiveContains(query)
        }
    }
  }

  private func chooseProfile(importing: Bool) {
    let panel = importing ? NSOpenPanel() : NSSavePanel()
    panel.allowedContentTypes = [.json]
    panel.nameFieldStringValue = "profile.json"
    panel.begin { response in
      guard response == .OK, let url = panel.url else { return }
      do {
        if importing {
          let handle = try FileHandle(forReadingFrom: url)
          defer { try? handle.close() }
          let limit = 256 * 1024
          let data = try handle.read(upToCount: limit + 1) ?? Data()
          guard data.count <= limit else { throw SimulatorError("The profile exceeds 256 KB.") }
          try model.importServiceProfile(data)
        } else {
          try ServiceProfileFile(categories: model.keptCategoryIDs, labels: model.keptServiceLabels)
            .data().write(to: url, options: .atomic)
        }
      } catch {
        profileError = error.localizedDescription
      }
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      VStack(alignment: .leading, spacing: 5) {
        HStack {
          Text("Services to keep")
            .font(.headline)
          Spacer()
          Menu {
            Button("Import Profile…") { chooseProfile(importing: true) }
            Button("Export Profile…") { chooseProfile(importing: false) }
          } label: {
            Label("Profile Files", systemImage: "doc")
          }
          .menuStyle(.borderlessButton)
          .fixedSize()
          .disabled(model.categories.isEmpty)
          Button("Maximum Slim") { reset = true }
            .buttonStyle(.plain)
            .foregroundStyle(.tint)
            .disabled(
              (model.keptCategoryIDs.isEmpty && model.keptServiceLabels.isEmpty))
        }
        Text(
          "Turn on services your tests need. Both Slim and Full Slim & Clean honor these choices. RAM estimates may overlap."
        )
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
      }

      SidebarServiceSearch(text: $serviceSearchText)
      Label(
        "\(model.disabledDaemonCount) optional services to disable · Accessibility and UI testing protected",
        systemImage: "lock.shield"
      )
      .font(.callout).foregroundStyle(.secondary)
      ScrollView {
        VStack(alignment: .leading, spacing: 8) {
          ForEach(filteredMemoryCategories) { category in
            CategoryToggle(
              category: category,
              serviceQuery: serviceSearchText
            )
          }

          if !serviceSearchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && filteredMemoryCategories.isEmpty
          {
            Text("No services match \u{201c}\(serviceSearchText)\u{201d}")
              .font(.subheadline)
              .foregroundStyle(.secondary)
              .frame(maxWidth: .infinity, minHeight: 72)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)

      }
    }
    .padding(18)
    .confirmationDialog("Remove all optional service exceptions?", isPresented: $reset) {
      Button("Use Maximum Slim", role: .destructive) { model.resetProfile() }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text(
        "This resets Memory and Compatibility choices for future operations. Protected services stay available."
      )
    }
    .alert(
      "Profile error",
      isPresented: Binding(get: { profileError != nil }, set: { if !$0 { profileError = nil } })
    ) {
      Button("OK") { profileError = nil }
    } message: {
      Text(profileError ?? "")
    }
  }
}

private struct SidebarServiceSearch: View {
  @Binding var text: String

  var body: some View {
    HStack(spacing: 7) {
      Image(systemName: "magnifyingglass")
        .foregroundStyle(.secondary)

      TextField("Find a service", text: $text)
        .textFieldStyle(.plain)
        .accessibilityLabel("Find a service")

      if !text.isEmpty {
        Button {
          text = ""
        } label: {
          Image(systemName: "xmark.circle.fill")
            .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .help("Clear service search")
      }
    }
    .padding(.horizontal, 9)
    .frame(height: 29)
    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 7))
    .overlay {
      RoundedRectangle(cornerRadius: 7)
        .stroke(Color(nsColor: .separatorColor).opacity(0.7), lineWidth: 0.5)
    }
  }
}

private struct CategoryToggle: View {
  @Environment(AppModel.self) private var model
  let category: SlimCategory
  let serviceQuery: String
  @State private var isExpanded = false

  private var isKeptEnabled: Binding<Bool> {
    Binding(
      get: { model.categoryIsKept(category) },
      set: { model.setCategory(category, keptEnabled: $0) }
    )
  }

  private var showsServices: Bool {
    isExpanded || !normalizedQuery.isEmpty
  }

  private var serviceCount: Int {
    category.labels.count + category.alwaysEnabledServices.count
  }

  private var normalizedQuery: String {
    serviceQuery.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private var categoryMetadataMatchesQuery: Bool {
    guard !normalizedQuery.isEmpty else { return false }
    return category.name.localizedCaseInsensitiveContains(normalizedQuery)
      || category.description.localizedCaseInsensitiveContains(normalizedQuery)
      || category.downside.localizedCaseInsensitiveContains(normalizedQuery)
  }

  private var visibleLabels: [String] {
    guard !normalizedQuery.isEmpty, !categoryMetadataMatchesQuery else { return category.labels }
    return category.labels.filter {
      $0.localizedCaseInsensitiveContains(normalizedQuery)
        || category.serviceDescription(for: $0).localizedCaseInsensitiveContains(normalizedQuery)
    }
  }

  private var visibleAlwaysEnabledServices: [AlwaysEnabledService] {
    guard !normalizedQuery.isEmpty, !categoryMetadataMatchesQuery else {
      return category.alwaysEnabledServices
    }
    return category.alwaysEnabledServices.filter {
      $0.label.localizedCaseInsensitiveContains(normalizedQuery)
        || $0.reason.localizedCaseInsensitiveContains(normalizedQuery)
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(alignment: .top, spacing: 10) {
        Button {
          withAnimation(.easeInOut(duration: 0.16)) {
            isExpanded.toggle()
          }
        } label: {
          HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: showsServices ? "chevron.down" : "chevron.right")
              .font(.caption2.weight(.bold))
              .foregroundStyle(.secondary)
              .frame(width: 9)

            Text(category.name)
              .font(.headline)
              .fixedSize(horizontal: false, vertical: true)

            Text("\(serviceCount)")
              .font(.caption2.monospacedDigit())
              .foregroundStyle(.secondary)
              .padding(.horizontal, 5)
              .padding(.vertical, 1)
              .background(.quaternary, in: Capsule())
          }
        }
        .buttonStyle(.plain)
        .help(showsServices ? "Hide individual services" : "Show individual services")

        Spacer(minLength: 4)

        Toggle("Keep \(category.name) enabled", isOn: isKeptEnabled)
          .labelsHidden()
          .toggleStyle(.switch)
          .padding(.top, 1)
          .help("Keep all controllable services in \(category.name) enabled")
      }

      HStack {
        Text(
          ["siri", "search", "telemetry", "photos", "mdm"].contains(category.id)
            ? "Usually safe to disable" : "Keep if your app uses this feature"
        )
        .font(.callout).foregroundStyle(.secondary)
        Spacer()
        Text(
          "\(category.labels.filter(model.serviceIsKept).count) of \(category.labels.count) kept"
        )
        .font(.caption).foregroundStyle(.secondary)
        Label(category.approximateMemoryText, systemImage: "memorychip")
          .font(.caption.weight(.semibold))
          .foregroundStyle(.blue)
          .padding(.horizontal, 7)
          .padding(.vertical, 3)
          .background(Color.blue.opacity(0.1), in: Capsule())
          .help(category.approximateMemoryText)
      }

      Text(category.downside)
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)

      if showsServices {
        Divider()

        VStack(alignment: .leading, spacing: 6) {
          ForEach(visibleLabels, id: \.self) { label in
            ServiceToggle(label: label, category: category)
          }

          ForEach(visibleAlwaysEnabledServices) { service in
            AlwaysEnabledServiceRow(service: service)
          }
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
      }
    }
    .padding(10)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 9))
  }
}

private struct ServiceToggle: View {
  @Environment(AppModel.self) private var model
  let label: String
  let category: SlimCategory

  private var isKeptEnabled: Binding<Bool> {
    Binding(
      get: { model.serviceIsKept(label) },
      set: { model.setService(label, in: category, keptEnabled: $0) }
    )
  }

  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: "gearshape.2")
        .font(.caption)
        .foregroundStyle(.secondary)
        .frame(width: 15)

      VStack(alignment: .leading, spacing: 2) {
        Text(label)
          .font(.caption.monospaced())
          .lineLimit(2)
          .textSelection(.enabled)
        Text(category.serviceDescription(for: label))
          .font(.callout)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }

      Spacer(minLength: 4)

      Toggle("Keep \(label) enabled", isOn: isKeptEnabled)
        .labelsHidden()
        .toggleStyle(.switch)
        .controlSize(.mini)
    }
    .padding(.horizontal, 8)
    .padding(.vertical, 6)
    .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 7))
  }
}

private struct AlwaysEnabledServiceRow: View {
  let service: AlwaysEnabledService

  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: "lock.fill")
        .font(.caption)
        .foregroundStyle(.blue)
        .frame(width: 15)

      VStack(alignment: .leading, spacing: 2) {
        Text(service.label)
          .font(.caption.monospaced())
          .lineLimit(2)
          .textSelection(.enabled)
        Text(service.reason)
          .font(.caption2)
          .foregroundStyle(.secondary)
      }

      Spacer(minLength: 4)

      Text("Always on")
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.blue)
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(Color.blue.opacity(0.1), in: Capsule())
    }
    .padding(.horizontal, 8)
    .padding(.vertical, 6)
    .background(Color.blue.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
  }
}
