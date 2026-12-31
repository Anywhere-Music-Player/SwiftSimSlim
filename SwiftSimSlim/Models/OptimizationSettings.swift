import Foundation

/// Defaults for future operations. A confirmation or a queued batch gets its own value copy.
struct OptimizationSettings: Codable, Equatable, Sendable {
  static let key = "optimizationSettings.v1"
  static let cleanable = Set(DiskStore.categories.filter(\.canClean).map(\.id))
  static let idleDelays = [30, 60, 120, 300]
  static let parallelRange = 1...8
  static let defaultParallelism = 2
  static let previewIntervals = [2, 4, 8, 15]

  var keptCategories: Set<String> = []
  var keptLabels: Set<String> = []
  // Missing in older preferences. An absent selection keeps all four services enabled.
  private var highRiskOff: Set<ServiceCatalog.HighRisk>?
  var disabledHighRisk: Set<ServiceCatalog.HighRisk> {
    get { highRiskOff ?? [] }
    set { highRiskOff = newValue.isEmpty ? nil : newValue }
  }
  var cleanup = cleanable
  var preserveBootState = true
  var stopIdleByDefault = true
  var idleSeconds = 30
  var previewSeconds = 4

  // Older profiles have no stored limit. Keep their other preferences intact.
  private var parallelLimit: Int?
  var parallelOperations: Int {
    get {
      guard let parallelLimit, Self.parallelRange.contains(parallelLimit) else {
        return Self.defaultParallelism
      }
      return parallelLimit
    }
    set {
      parallelLimit =
        Self.parallelRange.contains(newValue) && newValue != Self.defaultParallelism
        ? newValue : nil
    }
  }

  static func load(from defaults: UserDefaults) -> Self {
    guard let data = defaults.data(forKey: key),
      var value = try? JSONDecoder().decode(Self.self, from: data)
    else { return Self() }
    value.keptCategories.formIntersection(ServiceCatalog.categories.map(\.id))
    value.keptLabels.formIntersection(ServiceCatalog.slimmable)
    value.cleanup.formIntersection(cleanable)
    if !idleDelays.contains(value.idleSeconds) { value.idleSeconds = 30 }
    if !previewIntervals.contains(value.previewSeconds) { value.previewSeconds = 4 }
    return value
  }

  func save(to defaults: UserDefaults) {
    if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
  }

  var kept: Set<String> {
    ServiceCatalog.categories.reduce(into: keptLabels) { result, category in
      if keptCategories.contains(category.id) { result.formUnion(category.labels) }
    }
  }

  var disabled: Set<String> {
    ServiceCatalog.slimmable.subtracting(kept).union(disabledHighRisk.map(\.rawValue))
  }

  var isMaximumSlim: Bool { kept.isEmpty && disabledHighRisk.isEmpty }

  // Break up a whole-category selection only if a specific exception changes.
  mutating func setLabels(_ labels: Set<String>, keep: Bool) {
    guard !labels.isEmpty, labels.isSubset(of: ServiceCatalog.slimmable) else { return }
    if keep {
      keptLabels.formUnion(labels)
    } else {
      // StoreKit and iCloud share account services. Keep independent selections intact.
      for category in ServiceCatalog.categories
      where keptCategories.contains(category.id) && labels.isSubset(of: category.labels) {
        keptCategories.remove(category.id)
        keptLabels.formUnion(category.labels)
      }
      keptLabels.subtract(labels)
    }
  }

  static let push: Set<String> = ["com.apple.apsd"]
  static let purchases: Set<String> = [
    "com.apple.storekitd", "com.apple.appstored", "com.apple.appstorecomponentsd",
    "com.apple.itunesstored", "com.apple.amsaccountsd", "com.apple.amsengagementd",
    "com.apple.amsondevicestoraged",
  ]
}
