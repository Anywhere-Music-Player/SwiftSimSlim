import Foundation
import Testing

@testable import SwiftSimSlim

@Test @MainActor func settingsPersistAndMaximumProtectsTesting() throws {
  let suite = "SwiftSimSlim-settings-" + UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let app = AppModel(deviceSets: [], defaults: defaults)
  #expect(app.settings.disabled == ServiceCatalog.slimmable)
  #expect(app.settings.cleanup == Set(DiskStore.categories.filter(\.canClean).map(\.id)))
  #expect(app.settings.stopIdleByDefault)
  let protected: Set<String> = [
    "com.apple.VoiceOverTouch", "com.apple.AccessibilityUIServer", "com.apple.testmanagerd",
    "com.apple.accessibility.axremoted", "com.apple.accessibility.axassetsd", "com.apple.voiced",
    "com.apple.gamed", "com.apple.assistantd", "com.apple.sharingd",
  ]
  #expect(protected.isDisjoint(with: app.settings.disabled))
  #expect(app.settings.disabled.contains("com.apple.nsurlsessiond"))
  let widgets = try #require(app.categories.first { $0.id == "widgets" })
  app.setCategory(widgets, keptEnabled: true)
  app.settings.setLabels(OptimizationSettings.push, keep: true)
  app.settings.setLabels(OptimizationSettings.purchases, keep: true)
  #expect(app.operations.heavyLimit == 2)
  app.settings.parallelOperations = 8
  #expect(app.operations.heavyLimit == 8)
  app.settings.idleSeconds = 60
  app.settings.previewSeconds = 8
  app.settings.stopIdleByDefault = false
  app.preserveBootState = false
  app.selectedDiskCleanupCategoryIDs = []
  let reopened = AppModel(deviceSets: [], defaults: defaults)
  #expect(reopened.settings == app.settings)
  #expect(reopened.operations.heavyLimit == 8)
  #expect(reopened.selectedDiskCleanupCategoryIDs.isEmpty)
  #expect(
    reopened.settings.kept.isSuperset(
      of: OptimizationSettings.push.union(OptimizationSettings.purchases)))
  #expect(reopened.settings.kept.contains("com.apple.linkd"))
  #expect(
    try ServiceCatalog.desired(except: reopened.keptCategoryIDs, keep: reopened.keptServiceLabels)
      == reopened.settings.disabled)
  reopened.settings = OptimizationSettings()
  #expect(reopened.operations.heavyLimit == 2)
  #expect(OptimizationSettings.load(from: defaults) == OptimizationSettings())
}

@Test func olderSettingsPreserveChoicesAndDefaultToTwoParallelOperations() throws {
  let suite = "SwiftSimSlim-parallel-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  var settings = OptimizationSettings()
  settings.preserveBootState = false
  let data = try JSONEncoder().encode(settings)
  var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
  for limit: Int? in [nil, 0, 9] {
    json["parallelLimit"] = limit
    defaults.set(try JSONSerialization.data(withJSONObject: json), forKey: OptimizationSettings.key)
    let loaded = OptimizationSettings.load(from: defaults)
    #expect(!loaded.preserveBootState)
    #expect(loaded.parallelOperations == 2)
  }
}

@Test @MainActor func backgroundTransfersShareOnePreferenceAndPreserveWebExceptions() throws {
  let suite = "SwiftSimSlim-transfers-" + UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let app = AppModel(deviceSets: [], defaults: defaults)
  let label = "com.apple.nsurlsessiond"
  let category = try #require(app.categories.first { $0.labels.contains(label) })
  #expect(category.risk == .medium)
  #expect(!app.serviceIsKept(label))
  app.settings.setLabels([ServiceCatalog.backgroundTransfers], keep: true)
  #expect(app.serviceIsKept(label))
  #expect(app.settings.disabled == ServiceCatalog.slimmable.subtracting([label]))
  let reopened = AppModel(deviceSets: [], defaults: defaults)
  #expect(reopened.serviceIsKept(label))
  reopened.setService(label, in: category, keptEnabled: false)
  #expect(reopened.settings.disabled == ServiceCatalog.slimmable)
  reopened.setCategory(category, keptEnabled: true)
  reopened.settings.setLabels([ServiceCatalog.backgroundTransfers], keep: false)
  #expect(reopened.effectiveKeptLabels == Set(category.labels).subtracting([label]))
  #expect(
    try ServiceCatalog.desired(except: reopened.keptCategoryIDs, keep: reopened.keptServiceLabels)
      == reopened.settings.disabled)
  reopened.resetProfile()
  #expect(reopened.settings.disabled == ServiceCatalog.slimmable)
}

@Test @MainActor func settingsShareServicesAcrossCategoriesAndValidateStoredValues() throws {
  let suite = "SwiftSimSlim-settings-" + UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let app = AppModel(deviceSets: [], defaults: defaults)
  let store = try #require(app.categories.first { $0.id == "store" })
  let cloud = try #require(app.categories.first { $0.id == "icloud" })
  app.setCategory(store, keptEnabled: true)
  app.setCategory(cloud, keptEnabled: true)
  let before = app.settings.kept
  app.settings.setLabels(OptimizationSettings.push, keep: false)
  #expect(app.settings.kept == before.subtracting(OptimizationSettings.push))
  #expect(app.categoryIsKept(cloud))
  #expect(!app.categoryIsKept(store))
  app.settings.setLabels(OptimizationSettings.push, keep: true)
  #expect(app.settings.kept == before)
  app.settings.cleanup = ["logs", "unknown"]
  app.settings.previewSeconds = 0
  app.settings.idleSeconds = -30
  app.keptServiceLabels = ["unknown", "com.apple.voiced"]
  app.keptCategoryIDs = ["bogus"]
  let checked = OptimizationSettings.load(from: defaults)
  #expect(checked.cleanup == ["logs"])
  #expect(checked.previewSeconds == 4 && checked.idleSeconds == 30)
  #expect(checked.kept.isEmpty)
}

@Test @MainActor func purchaseAndCloudShortcutsKeepSharedAccountsInEitherOrder() throws {
  let suite = "SwiftSimSlim-compatibility-" + UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let app = AppModel(deviceSets: [], defaults: defaults)
  let cloud = try #require(app.categories.first { $0.id == "icloud" })
  let purchases = OptimizationSettings.purchases
  for cloudFirst in [true, false] {
    app.resetProfile()
    if cloudFirst { app.setCategory(cloud, keptEnabled: true) }
    app.settings.setLabels(purchases, keep: true)
    if !cloudFirst { app.setCategory(cloud, keptEnabled: true) }
    #expect(app.settings.kept == purchases.union(cloud.labels))
    app.setCategory(cloud, keptEnabled: false)
    #expect(app.settings.kept == purchases)
    app.setCategory(cloud, keptEnabled: true)
    app.settings.setLabels(purchases, keep: false)
    #expect(app.settings.kept == Set(cloud.labels))
  }
}

@Test func idleChecksRespectLongerDelay() {
  var tracker = IdleServices()
  let job = IdleServices.Job(label: "com.apple.chronod", pid: 123)
  let start = ContinuousClock.now
  for seconds in [0, 15, 30, 45, 60] {
    let due = tracker.observe([job], at: start + .seconds(seconds), delay: .seconds(60))
    #expect(due == (seconds == 60 ? [job] : []))
  }
}

@Test func combinedCleanupRejectsProtectedLabelsBeforeReadingDevice() async {
  let fake = FakeSimulator()
  let backend = SwiftSimSlimBackend(
    runner: CommandRunner(executor: { try await fake.execute($0, $1) }), deviceSets: ["/fixture"])
  for label in ServiceCatalog.compatibility.union(["com.apple.unknown"]) {
    await #expect(throws: SimulatorError.self) {
      _ = try await backend.fullSlimAndClean(
        udid: fake.udid, preserveBootState: true, disabledServices: [label],
        save: { _ in Issue.record("Unexpected backup") })
    }
  }
  #expect(await fake.commands.isEmpty)
}

@Test @MainActor func combinedCleanupUsesOnlyConfirmedSettings() async throws {
  let files = try Fixture()
  defer { files.remove() }
  let data = try files.directory("data").resolvingSymlinksInPath()
  let cache = try files.file("data/Library/Caches/disposable")
  let speech = try files.file(
    "data/private/var/MobileAsset/AssetsV2/com_apple_MobileAsset_TTSAXResourceModelAssets/model")
  let log = try files.file("data/Library/Logs/keep")
  let fake = FakeSimulator(dataPath: data.path)
  await fake.writeOverrides([
    "com.apple.voiced", "com.apple.accessibility.axassetsd", "com.apple.apsd",
  ])
  let suite = "SwiftSimSlim-settings-" + UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let model = AppModel(
    deviceSets: ["/settings-fixture"],
    runner: CommandRunner(executor: { try await fake.execute($0, $1) }), defaults: defaults,
    automaticallyMeasureDisk: false,
    backupStore: ServiceBackupStore(directory: files.root.appendingPathComponent("backups")),
    writeOverrides: { _, desired in await fake.writeOverrides(desired) })
  await model.load()
  let device = try #require(model.devices.first)
  model.setIdleMonitoring(true, for: device)
  model.settings.setLabels(OptimizationSettings.push, keep: true)
  model.settings.cleanup = ["caches"]
  let reviewed = model.settings
  model.settings = OptimizationSettings()
  await model.fullSlimAndClean(
    [device], preserveBootState: true, disabledServices: reviewed.disabled,
    categories: reviewed.cleanup, stopIdle: true)
  #expect(await fake.disabled == ServiceCatalog.slimmable.subtracting(OptimizationSettings.push))
  #expect(!model.monitorsIdleServices(device))
  #expect(!DiskStore.exists(cache) && DiskStore.exists(log) && DiskStore.exists(speech))
  #expect(model.settings == OptimizationSettings())
}

@Test @MainActor func highRiskServicesRequireExplicitSelection() throws {
  let suite = "SwiftSimSlim-high-risk-" + UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let model = AppModel(deviceSets: [], defaults: defaults)
  model.settings.setLabels(OptimizationSettings.push, keep: true)
  let original = model.settings.disabled
  #expect(original.isDisjoint(with: ServiceCatalog.highRisk))
  for service in ServiceCatalog.HighRisk.allCases {
    model.settings.disabledHighRisk = [service]
    let saved = OptimizationSettings.load(from: defaults)
    #expect(saved.disabled == original.union([service.rawValue]))
    let snapshot = try ServiceProfileSnapshot(
      categories: saved.keptCategories, labels: saved.keptLabels, preserveBootState: true,
      disabledHighRisk: saved.disabledHighRisk)
    model.settings.disabledHighRisk = []
    #expect(snapshot.desired == saved.disabled)
    #expect(model.settings.disabled == original)
  }
  model.settings.disabledHighRisk = [.voiceOver]
  try model.importServiceProfile(Data("{}".utf8))
  #expect(model.settings.isMaximumSlim)
  model.settings.disabledHighRisk = [.testing]
  model.resetProfile()
  #expect(model.settings == OptimizationSettings())
}
