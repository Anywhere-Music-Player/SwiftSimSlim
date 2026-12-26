import Foundation
import Testing

@testable import SwiftSimSlim

@Test func creationPicksNewestCompatibleInstalledIOS() throws {
  let model = CreationCatalog.DeviceType(
    identifier: "com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro", name: "iPhone 18 Pro")
  func runtime(
    _ version: String, available: Bool = true, supports: Bool = true, platform: String = "iOS"
  ) -> CreationCatalog.Runtime {
    .init(
      identifier: "com.apple.CoreSimulator.SimRuntime.\(platform)-\(version)", name: version,
      version: version, isAvailable: available, supportedDeviceTypes: supports ? [model] : [])
  }
  let catalog = CreationCatalog(runtimes: [
    runtime("27.2"), runtime("28.1", available: false), runtime("28.0", supports: false),
    runtime("27.10"), runtime("29.0", platform: "tvOS"),
  ])
  #expect(catalog.models.map(\.id) == [model.id])
  #expect(try catalog.resolve(modelID: model.id, runtimeID: nil).version == "27.10")
  #expect(try catalog.resolve(modelID: model.id, runtimeID: runtime("27.2").id).version == "27.2")
  #expect(throws: SimulatorError.self) {
    try catalog.resolve(modelID: model.id, runtimeID: runtime("28.0").id)
  }
  #expect(throws: SimulatorError.self) { try catalog.resolve(modelID: "all", runtimeID: nil) }
}

@Test func offlineProfileGuardsAndBackup() async throws {
  let fake = FakeSimulator()
  let backend = SwiftSimSlimBackend(
    runner: CommandRunner(executor: { try await fake.execute($0, $1) }),
    deviceSets: ["test-set"], writeOverrides: { _, desired in await fake.writeOverrides(desired) })
  _ = try await backend.shutdown(udid: fake.udid)
  let device = try await backend.profileDevice(fake.udid)
  let desired = ServiceCatalog.slimmable
  let current: Set<String> = ["unmanaged"]
  try await backend.prepareWithoutBoot(
    device: device, desired: [], expected: [], read: { _ in current },
    save: { _ in Issue.record("No-op must keep the previous backup") })
  await #expect(throws: SimulatorError.self) {
    try await backend.prepareWithoutBoot(
      device: device, desired: desired, expected: desired, read: { _ in current },
      save: { _ in Issue.record("Stale preview") })
  }
  await #expect(throws: SimulatorError.self) {
    try await backend.prepareWithoutBoot(
      device: device, desired: desired, expected: [], read: { _ in current },
      save: { _ in throw SimulatorError("No backup space") })
  }
  #expect(await fake.disabled.isEmpty)
  try await backend.prepareWithoutBoot(
    device: device, desired: desired, expected: [], read: { _ in current },
    save: { backup in
      #expect(backup.offline == true)
      #expect(backup.disabled == current)
      #expect(backup.bootState == "Shutdown")
    })
  #expect(await fake.disabled == desired)
  #expect(await fake.state == "Shutdown")
  #expect(await fake.commands.allSatisfy { !$0.contains("boot") && !$0.contains("spawn") })
  await fake.writeOverrides([])
  await #expect(throws: SimulatorError.self) {
    try await backend.prepareWithoutBoot(
      device: device, desired: desired, expected: [], read: { _ in [] },
      save: { _ in _ = try await backend.boot(udid: fake.udid) })
  }
  #expect(await fake.disabled.isEmpty)
}

@Test @MainActor func offlineStatusSurvivesRelaunchAndVerifiesExactLabels() async throws {
  let fake = FakeSimulator()
  let runner = CommandRunner(executor: { try await fake.execute($0, $1) })
  let backend = SwiftSimSlimBackend(runner: runner, deviceSets: ["test-set"])
  _ = try await backend.shutdown(udid: fake.udid)
  let suite = "SwiftSimSlim-Offline-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
  defer {
    defaults.removePersistentDomain(forName: suite)
    try? FileManager.default.removeItem(at: root)
  }
  let store = ServiceBackupStore(directory: root)
  func makeModel() -> AppModel {
    AppModel(
      deviceSets: ["test-set"], runner: runner, defaults: defaults,
      automaticallyMeasureDisk: false, backupStore: store,
      writeOverrides: { _, value in await fake.writeOverrides(value) })
  }
  let model = makeModel()
  await model.refresh()
  let device = try #require(model.devices.first)
  let profile = try ServiceProfileSnapshot(
    categories: [], labels: ["com.apple.swcd"], preserveBootState: false)
  await model.previewProfile(profile, for: [device])
  let plan = try #require(model.servicePlans[device.udid])
  await model.applyReviewedProfile(profile, plans: [plan], to: [device], withoutBoot: true)
  #expect(await fake.state == "Shutdown")
  #expect(model.slimState(for: device) == .pending)
  #expect(!model.stateIsCached(for: device))
  let reopened = makeModel()
  #expect(reopened.slimState(for: device) == .pending)
  await fake.writeOverrides(ServiceCatalog.slimmable.subtracting(["com.apple.apsd"]))
  _ = try await backend.boot(udid: fake.udid)
  await reopened.refresh()
  let booted = try #require(reopened.devices.first)
  #expect(booted.managedDisabled == profile.disabledCount)
  #expect(reopened.slimState(for: booted) == .mismatch)
  await fake.writeOverrides(profile.desired)
  await reopened.refresh()
  let verified = try #require(reopened.devices.first)
  #expect(
    reopened.slimState(for: verified)
      == .partial(disabled: profile.disabledCount, total: device.managedTotal))
  #expect(makeModel().stateIsCached(for: device))
}

/// Opt-in only. The device set must be new and empty. Never accept an existing UUID.
@Test(.enabled(if: ProcessInfo.processInfo.environment["SWIFTSIMSLIM_CREATE_TEST_ROOT"] != nil))
func isolatedCreateAndPrepare() async throws {
  let path = try #require(ProcessInfo.processInfo.environment["SWIFTSIMSLIM_CREATE_TEST_ROOT"])
  let root = URL(fileURLWithPath: path, isDirectory: true)
  let set = root.appendingPathComponent("Devices")
  try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
  try FileManager.default.createDirectory(at: set, withIntermediateDirectories: false)
  let backend = SwiftSimSlimBackend(deviceSets: [set.path])
  let store = ServiceBackupStore(directory: root.appendingPathComponent("Backups"))
  let catalog = try await backend.creationCatalog()
  let model = try #require(catalog.models.first { $0.name.hasPrefix("iPhone") })
  let name = "SwiftSimSlim QA " + UUID().uuidString
  let devicesBefore = try await backend.listRaw()
  try #require(devicesBefore.isEmpty)
  var failure: Error?
  do {
    let device = try await backend.createDevice(
      modelID: model.id, runtimeID: nil, name: name, maximumSlim: true,
      save: { try await store.save($0) })
    try #require(device.set == set.path && device.name == name)
    let id = device.udid
    print("Created \(model.name) \(id) iOS \(device.osVersion)")
    #expect(try await store.load(id)?.offline == true)
    let offline = try await backend.previewProfile(udid: id, desired: ServiceCatalog.slimmable)
    try #require(
      offline.device.state == "Shutdown" && offline.disable.isEmpty && offline.enable.isEmpty)
    print(
      "Offline after Create: \(offline.device.state), \(offline.current.intersection(ServiceCatalog.slimmable).count) optional services disabled"
    )
    try await backend.bootAndWait(device)
    let live = try await backend.previewProfile(udid: id, desired: ServiceCatalog.slimmable)
    #expect(live.isLive)
    #expect(live.disable.isEmpty)
    #expect(live.enable.isEmpty)
    #expect(live.current.isDisjoint(with: ServiceCatalog.highRisk))
    print(
      "Live after Create: \(live.disable.count) missing, \(live.enable.count) unexpected, \(live.current.intersection(ServiceCatalog.highRisk).count) high risk disabled"
    )
    try await backend.stop(device)
    let custom = try ServiceCatalog.desired(except: ["widgets"], keep: [])
    let plan = try await backend.previewProfile(udid: id, desired: custom)
    try await backend.prepareWithoutBoot(
      device: plan.device, desired: custom, expected: plan.current,
      save: { try await store.save($0) })
    let saved = try #require(try await store.load(id))
    #expect(saved.disabled.intersection(ServiceCatalog.managed) == ServiceCatalog.slimmable)
    let stopped = try await backend.profileDevice(id)
    try #require(stopped.state == "Shutdown")
    try await backend.bootAndWait(stopped)
    let changed = try await backend.previewProfile(udid: id, desired: custom)
    #expect(changed.isLive && changed.disable.isEmpty && changed.enable.isEmpty)
    print(
      "Custom profile: \(stopped.state) until boot, \(changed.disable.count) missing, \(changed.enable.count) unexpected"
    )
  } catch { failure = error }
  let created = try await backend.listRaw()
  for device in created where device.name == name && device.set == set.path {
    _ = try await backend.delete(udid: device.udid)
    print("Deleted test simulator \(device.udid)")
  }
  #expect(try await backend.listRaw().isEmpty)
  if let failure { throw failure }
}
