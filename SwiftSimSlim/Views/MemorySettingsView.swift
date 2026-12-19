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
    VStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 10) {
        HStack(spacing: 12) {
          SidebarServiceSearch(text: $serviceSearchText)
          Menu("Profile Files") {
            Button("Import Profile…") { chooseProfile(importing: true) }
            Button("Export Profile…") { chooseProfile(importing: false) }
          }.fixedSize()
          Button("Maximum Slim") { reset = true }
            .disabled(model.settings.isMaximumSlim)
        }
        HStack {
          Text("Optional services").font(.headline)
          Spacer()
          Text("\(model.disabledDaemonCount) of \(ServiceCatalog.slimmable.count) to disable")
            .monospacedDigit().foregroundStyle(.secondary)
        }
        ServiceProfileGuide(hint: "Manage high-risk services in Compatibility.")
      }
      .padding(.horizontal, 20).padding(.top, 14)
      .fixedSize(horizontal: false, vertical: true)
      let matches = filteredMemoryCategories
      if matches.isEmpty {
        ContentUnavailableView.search(text: serviceSearchText)
      } else {
        Form {
          Section {
            ForEach(matches) { category in
              CategoryToggle(category: category, serviceQuery: serviceSearchText)
            }
          } footer: {
            Text(
              "RAM estimates can overlap. Expand a category for its impact and individual services."
            )
          }
        }
        .formStyle(.grouped)
        .frame(minHeight: 0, maxHeight: .infinity)
      }
    }
    .confirmationDialog("Remove all optional service exceptions?", isPresented: $reset) {
      Button("Use Maximum Slim", role: .destructive) { model.resetProfile() }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text(
        "This resets Memory and Compatibility for future operations. High-risk services will be enabled."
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
  @State private var searchExpanded = true

  private var isKeptEnabled: Binding<Bool> {
    Binding(
      get: { model.categoryIsKept(category) },
      set: { model.setCategory(category, keptEnabled: $0) }
    )
  }

  private var showsServices: Bool {
    normalizedQuery.isEmpty ? isExpanded : searchExpanded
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
    let kept = category.labels.filter(model.serviceIsKept).count
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 14) {
        Button {
          if normalizedQuery.isEmpty {
            isExpanded.toggle()
          } else {
            searchExpanded.toggle()
          }
        } label: {
          HStack(spacing: 9) {
            Image(systemName: showsServices ? "chevron.down" : "chevron.right")
              .font(.caption.weight(.semibold)).frame(width: 10).foregroundStyle(.secondary)
            Text(category.name).fontWeight(.medium).fixedSize(horizontal: false, vertical: true)
            if kept > 0 && kept < category.labels.count {
              Text("\(kept) kept").font(.caption).foregroundStyle(.tint)
            }
            Spacer(minLength: 0)
          }.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(showsServices ? "Expanded" : "Collapsed")
        .help(showsServices ? "Hide individual services" : "Show individual services")
        category.risk.badge
        Text("~\(category.approxMemoryMB) MB").monospacedDigit()
          .foregroundStyle(.secondary).help(category.approximateMemoryText)
        Toggle("Keep \(category.name) enabled", isOn: isKeptEnabled)
          .labelsHidden().toggleStyle(.switch).tint(category.risk.color)
      }
      if showsServices {
        VStack(alignment: .leading, spacing: 6) {
          Text(category.downside)
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
          ForEach(visibleLabels, id: \.self) { label in
            ServiceToggle(label: label, category: category)
          }
          ForEach(visibleAlwaysEnabledServices) { service in
            AlwaysEnabledServiceRow(service: service)
          }
        }
        .padding(.leading, 19)
        .padding(.bottom, 6)
      }
    }.padding(.vertical, 2)
      .onChange(of: normalizedQuery) { searchExpanded = true }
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
        .tint(category.risk.color)
        .controlSize(.small)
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

      Text("Required")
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
