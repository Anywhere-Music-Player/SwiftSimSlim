import Foundation
import Testing

@testable import SwiftSimSlim

private let storageAppID = "com.example.StorageFixture"
private let storageSet = "/synthetic-app-storage"

private struct AppStorageFixture {
  let files: Fixture
  let device: RawDevice
  let bundle: URL
  let data: URL
  let documents: URL
  let database: URL
  let shared: URL
  let media: URL

  init(udid: String = "00000000-0000-0000-0000-000000000031") throws {
    files = try Fixture()
    let root = try files.directory("data").resolvingSymlinksInPath()
    let bundleContainer = try files.directory(
      "data/Containers/Bundle/Application/" + UUID().uuidString)
    bundle = bundleContainer.appendingPathComponent("Fixture.app").resolvingSymlinksInPath()
    try FileManager.default.createDirectory(at: bundle, withIntermediateDirectories: true)
    data = try files.directory("data/Containers/Data/Application/" + UUID().uuidString)
      .resolvingSymlinksInPath()
    for container in [bundleContainer, data] {
      try Self.plist(
        ["MCMMetadataIdentifier": storageAppID],
        at: container.appendingPathComponent(AppStorageStore.metadata))
    }
    try Self.plist(
      ["CFBundleIdentifier": storageAppID, "CFBundleDisplayName": "Storage Fixture"],
      at: bundle.appendingPathComponent("Info.plist"))
    try Data(repeating: 1, count: 8192).write(to: bundle.appendingPathComponent("asset"))
    documents = try Self.file(data.appendingPathComponent("Documents/keep.txt"))
    database = try Self.file(data.appendingPathComponent("Library/Application Support/db.sqlite"))
    _ = try Self.file(data.appendingPathComponent("tmp/generated"))
    shared = try files.file(
      "data/Containers/Shared/AppGroup/" + UUID().uuidString + "/Documents/shared")
    media = try files.file("data/Media/DCIM/100APPLE/photo.JPG")
    device = RawDevice(
      udid: udid, name: "Storage fixture", state: "Shutdown",
      isAvailable: true, dataPath: root.path, set: storageSet, osVersion: "27.0")
  }

  static func plist(_ value: [String: String], at path: URL) throws {
    try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0).write(
      to: path)
  }
  static func file(_ path: URL) throws -> URL {
    try FileManager.default.createDirectory(
      at: path.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(repeating: 7, count: 8192).write(to: path)
    return path
  }
  func app() throws -> InstalledSimulatorApp {
    try #require(AppStorageStore.scan(device).apps.first)
  }
}

@Test func appStorageMeasuresPrivateDataWithoutSharedDoubleCounting() throws {
  let fixture = try AppStorageFixture()
  defer { fixture.files.remove() }
  let snapshot = try AppStorageStore.scan(fixture.device)
  let app = try #require(snapshot.apps.first)
  #expect(snapshot.apps.count == 1)
  #expect(app.name == "Storage Fixture")
  #expect(app.bundleID == storageAppID && app.canManage)
  #expect(
    app.documentsBytes
      == (try DiskStore.allocatedSize(fixture.documents.deletingLastPathComponent())))
  #expect(
    app.bundleBytes == (try DiskStore.allocatedSize(fixture.bundle.deletingLastPathComponent())))
  #expect(
    app.otherDataBytes
      == (try DiskStore.allocatedSize(fixture.data.appendingPathComponent("Library")))
      + (try DiskStore.allocatedSize(fixture.data.appendingPathComponent("tmp"))))
  #expect(snapshot.sharedBytes > 0 && snapshot.mediaBytes > 0)
  #expect(app.totalBytes == app.bundleBytes + (app.documentsBytes ?? 0) + (app.otherDataBytes ?? 0))
}

@Test func appStorageCountsHardLinksOnceAcrossPrivateDirectories() throws {
  let fixture = try AppStorageFixture()
  defer { fixture.files.remove() }
  let before = try fixture.app()
  for path in ["Library/linked", "tmp/linked"] {
    try FileManager.default.linkItem(
      at: fixture.documents, to: fixture.data.appendingPathComponent(path))
  }
  let after = try fixture.app()
  #expect(after.totalBytes == before.totalBytes)
  #expect(after.documentsBytes == before.documentsBytes)
  #expect(after.otherDataBytes == before.otherDataBytes)
}

@Test(arguments: [AppStorageAction.documents, .data])
func appStorageClearsOnlyChosenPrivateCategory(_ action: AppStorageAction) throws {
  let fixture = try AppStorageFixture()
  defer { fixture.files.remove() }
  let app = try fixture.app()
  try AppStorageStore.clear(fixture.device, app: app, action: action)
  #expect(DiskStore.exists(fixture.documents) == (action != .documents))
  #expect(DiskStore.exists(fixture.database) == (action != .data))
  for protected in [
    fixture.bundle, fixture.shared, fixture.media,
    fixture.data.appendingPathComponent(AppStorageStore.metadata),
    fixture.data.appendingPathComponent("Documents"),
    fixture.data.appendingPathComponent("Library"),
  ] { #expect(DiskStore.exists(protected)) }
}

@Test(arguments: [
  "symlink", "wrong-identity", "wrong-set", "booted", "duplicate-container", "system",
])
func appStorageRejectsUnsafeTargets(_ scenario: String) throws {
  let fixture = try AppStorageFixture()
  defer { fixture.files.remove() }
  var device = fixture.device
  var app = try fixture.app()
  switch scenario {
  case "symlink":
    let outside = try fixture.files.file("outside/precious")
    try FileManager.default.createSymbolicLink(
      at: fixture.data.appendingPathComponent("escape"), withDestinationURL: outside)
  case "wrong-identity":
    try AppStorageFixture.plist(
      ["MCMMetadataIdentifier": "com.other.App"],
      at: fixture.data.appendingPathComponent(AppStorageStore.metadata))
  case "wrong-set": device.set = "other-set"
  case "booted":
    device = .init(
      udid: device.udid, name: device.name, state: "Booted", isAvailable: true,
      dataPath: device.dataPath, set: device.set, osVersion: device.osVersion)
  case "duplicate-container":
    let duplicate = try fixture.files.directory(
      "data/Containers/Data/Application/" + UUID().uuidString)
    try AppStorageFixture.plist(
      ["MCMMetadataIdentifier": storageAppID],
      at: duplicate.appendingPathComponent(AppStorageStore.metadata))
  case "system":
    for container in [fixture.data, fixture.bundle.deletingLastPathComponent()] {
      try AppStorageFixture.plist(
        ["MCMMetadataIdentifier": "com.apple.Fixture"],
        at: container.appendingPathComponent(AppStorageStore.metadata))
    }
    try AppStorageFixture.plist(
      ["CFBundleIdentifier": "com.apple.Fixture"],
      at: fixture.bundle.appendingPathComponent("Info.plist"))
    app = try fixture.app()
  default: break
  }
  #expect(throws: SimulatorError.self) {
    try AppStorageStore.clear(device, app: app, action: .data)
  }
  #expect(DiskStore.exists(fixture.documents))
  #expect(DiskStore.exists(fixture.database))
  #expect(DiskStore.exists(fixture.shared))
}

private actor AppStorageCommands {
  let fixture: AppStorageFixture
  var booted: Bool
  var commands: [[String]] = []
  var mismatch = false
  var cancel = false
  var shutdownFails = false
  var keepPrivateData = false
  var rejectedBoots = 0
  var stagedBundle: URL?
  var deletion: Task<Void, Error>?
  init(_ fixture: AppStorageFixture, booted: Bool) {
    self.fixture = fixture
    self.booted = booted
  }
  func options(
    mismatch: Bool = false, cancel: Bool = false, shutdownFails: Bool = false,
    keepPrivateData: Bool = false, rejectedBoots: Int = 0, stagedBundle: URL? = nil
  ) {
    self.stagedBundle = stagedBundle
    self.rejectedBoots = rejectedBoots
    self.keepPrivateData = keepPrivateData
    self.mismatch = mismatch
    self.cancel = cancel
    self.shutdownFails = shutdownFails
  }
  func execute(_ executable: String, _ args: [String]) throws -> CommandResult {
    commands.append(args)
    var text = ""
    if args.contains("devices") {
      let json = try JSONSerialization.data(withJSONObject: [
        "devices": [
          "com.apple.CoreSimulator.SimRuntime.iOS-27-0": [
            [
              "udid": fixture.device.udid, "name": fixture.device.name,
              "state": booted ? "Booted" : "Shutdown",
              "isAvailable": true, "dataPath": fixture.device.dataPath!,
            ]
          ]
        ]
      ])
      return .init(data: json, errorData: Data(), status: 0)
    } else if args.contains("boot") {
      if rejectedBoots > 0 {
        rejectedBoots -= 1
        throw SimulatorError("An error occurred (domain=ROCKErrorDomain, code=1):")
      }
      booted = true
    } else if args.contains("shutdown") {
      if let stagedBundle { #expect(!DiskStore.exists(stagedBundle)) }
      if shutdownFails { throw CancellationError() }
      booted = false
    } else if args.contains("get_app_container") {
      if cancel { throw CancellationError() }
      text =
        mismatch ? "/outside/wrong" : (args.last == "app" ? fixture.bundle.path : fixture.data.path)
    } else if args.contains("uninstall") {
      #expect(booted)
      #expect(args.last == storageAppID)
      let container = fixture.bundle.deletingLastPathComponent()
      if let stagedBundle {
        try FileManager.default.moveItem(at: container, to: stagedBundle)
        deletion = Task {
          try await Task.sleep(for: .milliseconds(150))
          try FileManager.default.removeItem(at: stagedBundle)
        }
      } else {
        try FileManager.default.removeItem(at: container)
      }
      if !keepPrivateData { try FileManager.default.removeItem(at: fixture.data) }
    }
    return .init(data: Data(text.utf8), errorData: Data(), status: 0)
  }
}

@Test(arguments: [true, false], [AppStorageAction.uninstall, .documents, .data])
func appStorageBackendResolvesContainersAndRestoresBootState(
  _ booted: Bool, _ action: AppStorageAction
) async throws {
  let fixture = try AppStorageFixture()
  defer { fixture.files.remove() }
  let fake = AppStorageCommands(fixture, booted: booted)
  let backend = SwiftSimSlimBackend(
    runner: CommandRunner(executor: { try await fake.execute($0, $1) }), deviceSets: [storageSet])
  let app = try #require(try await backend.appStorage(udid: fixture.device.udid).apps.first)
  #expect(await fake.commands.allSatisfy { $0.contains("devices") })
  try await backend.manageApp(app, action: action)
  #expect(await fake.booted == booted)
  #expect(DiskStore.exists(fixture.bundle) == (action != .uninstall))
  #expect(DiskStore.exists(fixture.documents) == (action == .data))
  #expect(DiskStore.exists(fixture.database) == (action == .documents))
  #expect(DiskStore.exists(fixture.shared) && DiskStore.exists(fixture.media))
  let commands = await fake.commands
  #expect(commands.allSatisfy { $0.prefix(3) == ["simctl", "--set", storageSet] })
  #expect(commands.contains { $0.contains("get_app_container") })
  if action != .uninstall { #expect(commands.contains { $0.contains("shutdown") }) }
}

@Test(arguments: ["mismatch", "cancel", "shutdown-failure", "ambiguous"])
func appStorageBackendFailureDoesNotDeleteData(_ failure: String) async throws {
  let fixture = try AppStorageFixture()
  defer { fixture.files.remove() }
  let fake = AppStorageCommands(fixture, booted: true)
  await fake.options(
    mismatch: failure == "mismatch", cancel: failure == "cancel",
    shutdownFails: failure == "shutdown-failure")
  let backend = SwiftSimSlimBackend(
    runner: CommandRunner(executor: { try await fake.execute($0, $1) }),
    deviceSets: failure == "ambiguous" ? [storageSet, "other"] : [storageSet])
  do {
    try await backend.manageApp(fixture.app(), action: .data)
    Issue.record("Expected refusal")
  } catch {}
  #expect(DiskStore.exists(fixture.database))
  #expect(DiskStore.exists(fixture.documents))
  #expect(await fake.booted)
}

@Test func largeAppThresholdIsStrictAndCountsOnlyKnownPrivateSizes() {
  func app(
    _ bytes: Int64, id: String = storageAppID, documents: Int64? = 20_000_000,
    issue: String? = nil
  ) -> InstalledSimulatorApp {
    .init(
      udid: "fixture", deviceSet: storageSet, bundleID: id, name: "App",
      bundlePath: "/app", dataPath: "/data", bundleBytes: bytes, documentsBytes: documents,
      otherDataBytes: 10_000_000, issue: issue)
  }
  #expect(!app(69_999_999).isLargeApp)
  #expect(!app(70_000_000).isLargeApp)
  #expect(app(70_000_001).isLargeApp)
  #expect(!app(200_000_000, documents: nil).isLargeApp)
  #expect(!app(200_000_000, issue: "Ambiguous").isLargeApp)
  #expect(!app(200_000_000, id: "com.apple.System").isLargeApp)
}

@Test @MainActor func largeAppBatchSeparatesCopiesAndRechecksSizesBeforeUninstall() async throws {
  let fixtures = try (0..<3).map { _ in try AppStorageFixture(udid: UUID().uuidString) }
  defer { for fixture in fixtures { fixture.files.remove() } }
  let fakes = fixtures.map { AppStorageCommands($0, booted: false) }
  let queue = try fixtures[0].files.directory(
    "data/Library/Caches/com.apple.containermanagerd/System/Dead/deleting.batch")
  let staged = queue.appendingPathComponent(
    fixtures[0].bundle.deletingLastPathComponent().lastPathComponent)
  await fakes[0].options(stagedBundle: staged)
  try await AppStorageStore.background {
    // Copy one allocated payload so APFS can share its blocks across the fixtures.
    let payload = fixtures[0].data.appendingPathComponent("Documents/payload")
    let chunk = Data(repeating: 42, count: 1_000_000)
    try chunk.write(to: payload)
    let file = try FileHandle(forWritingTo: payload)
    for _ in 0..<100 { try file.write(contentsOf: chunk) }
    try file.close()
    for fixture in fixtures.dropFirst() {
      try FileManager.default.copyItem(
        at: payload, to: fixture.data.appendingPathComponent("Documents/payload"))
    }
  }
  let devices = fixtures.map { fixture in
    [
      "udid": fixture.device.udid, "name": fixture.device.name, "state": "Shutdown",
      "dataPath": fixture.device.dataPath!,
    ]
  }
  let runner = CommandRunner(executor: { executable, args in
    if args.contains("devices") {
      var current = devices
      for index in current.indices {
        if await fakes[index].booted { current[index]["state"] = "Booted" }
      }
      let list = try JSONSerialization.data(withJSONObject: [
        "devices": ["com.apple.CoreSimulator.SimRuntime.iOS-27-0": current]
      ])
      return .init(data: list, errorData: Data(), status: 0)
    }
    // A parallel device may still be booted when the first completion refreshes the list.
    if executable == "/usr/bin/pgrep" || args.contains("runtimes") {
      return .init(data: Data(), errorData: Data(), status: 1)
    }
    let index = try #require(fixtures.firstIndex { args.contains($0.device.udid) })
    return try await fakes[index].execute(executable, args)
  })
  let suite = "SwiftSimSlim-LargeApps-\(UUID())"
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let model = AppModel(
    deviceSets: [storageSet], runner: runner, defaults: defaults,
    automaticallyMeasureDisk: false,
    backupStore: ServiceBackupStore(directory: fixtures[0].files.root))
  await model.load()
  await model.inspectApps(model.devices)
  let apps = try fixtures.map { fixture in
    try #require(model.appStorageSnapshots[fixture.device.udid]?.apps.first)
  }
  #expect(Set(apps).count == 3 && apps.allSatisfy(\.isLargeApp))
  for fake in fakes { #expect(await fake.commands.isEmpty) }

  // The second copy shrinks after review. The third was never selected.
  try FileManager.default.removeItem(at: fixtures[1].documents.deletingLastPathComponent())
  await model.uninstallLargeApps([apps[0], apps[1]], on: model.devices)
  let deletion = try #require(await fakes[0].deletion)
  try await deletion.value
  #expect(model.uninstalledApps[apps[0].udid] == [apps[0]])
  #expect(model.appStorageErrors[apps[1].udid]?.contains("100 MB") == true)
  #expect(model.operations.entries.isEmpty)
  #expect(!DiskStore.exists(fixtures[0].bundle))
  #expect(!DiskStore.exists(staged))
  #expect(!DiskStore.exists(fixtures[0].data))
  #expect(DiskStore.exists(fixtures[1].bundle))
  #expect(DiskStore.exists(fixtures[2].bundle))
  #expect(await fakes[2].commands.isEmpty)
  for fake in fakes { #expect(await fake.booted == false) }
  for fixture in fixtures {
    #expect(DiskStore.exists(fixture.shared) && DiskStore.exists(fixture.media))
  }
  #expect(await fakes[1].commands.allSatisfy { !$0.contains("uninstall") })
  #expect(await fakes[0].commands.filter { $0.contains("uninstall") }.count == 1)
}

@Test func uninstallReportsRetainedPrivateDataWithoutDeletingItManually() async throws {
  let fixture = try AppStorageFixture()
  defer { fixture.files.remove() }
  let fake = AppStorageCommands(fixture, booted: false)
  await fake.options(keepPrivateData: true)
  let backend = SwiftSimSlimBackend(
    runner: CommandRunner(executor: { try await fake.execute($0, $1) }), deviceSets: [storageSet])
  await #expect(throws: SimulatorError.self) {
    try await backend.manageApp(fixture.app(), action: .uninstall)
  }
  #expect(!DiskStore.exists(fixture.bundle))
  #expect(DiskStore.exists(fixture.documents))
  #expect(await fake.booted == false)
}

@Test(arguments: [1, 2])
func appStorageRetriesOnlyRejectedStartupOnce(_ failures: Int) async throws {
  let fixture = try AppStorageFixture()
  defer { fixture.files.remove() }
  let fake = AppStorageCommands(fixture, booted: false)
  await fake.options(rejectedBoots: failures)
  let backend = SwiftSimSlimBackend(
    runner: CommandRunner(executor: { try await fake.execute($0, $1) }), deviceSets: [storageSet])
  let app = try fixture.app()
  if failures == 1 {
    try await backend.manageApp(app, action: .uninstall)
  } else {
    await #expect(throws: SimulatorError.self) {
      try await backend.manageApp(app, action: .uninstall)
    }
  }
  let commands = await fake.commands
  #expect(commands.filter { $0.contains("boot") }.count == 2)
  #expect(commands.filter { $0.contains("uninstall") }.count == (failures == 1 ? 1 : 0))
  #expect(await fake.booted == false)
}

@Test func appStorageWaitsForOnlyTheReviewedDeletionJobs() async throws {
  let fixture = try AppStorageFixture()
  defer { fixture.files.remove() }
  let app = try fixture.app()
  let backend = SwiftSimSlimBackend(deviceSets: [])
  let job = "data/Library/Caches/com.apple.containermanagerd/System/Dead/deleting.fixture/"
  let unrelated = try fixture.files.file(job + UUID().uuidString + "/unrelated")
  let ids = app.containerIDs
  #expect(ids.count == 2)
  try await backend.waitForAppRemoval(fixture.device, containerIDs: ids, timeout: .zero)
  for container in [fixture.bundle.deletingLastPathComponent(), fixture.data] {
    let staged = try fixture.files.directory(job + container.lastPathComponent)
    await #expect(throws: SimulatorError.self) {
      try await backend.waitForAppRemoval(fixture.device, containerIDs: ids, timeout: .zero)
    }
    #expect(DiskStore.exists(staged))
    try FileManager.default.removeItem(at: staged)
  }
  try await backend.waitForAppRemoval(fixture.device, containerIDs: ids, timeout: .zero)
  #expect(DiskStore.exists(unrelated))
}
