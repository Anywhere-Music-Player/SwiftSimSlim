import Foundation

struct CreationCatalog: Decodable, Sendable {
  struct DeviceType: Decodable, Identifiable, Sendable {
    let identifier: String
    let name: String
    var id: String { identifier }
  }

  struct Runtime: Decodable, Identifiable, Sendable {
    let identifier: String
    let name: String
    let version: String
    let isAvailable: Bool
    let supportedDeviceTypes: [DeviceType]?
    var id: String { identifier }
  }

  let runtimes: [Runtime]

  var available: [Runtime] {
    runtimes.filter {
      $0.isAvailable && $0.id.hasPrefix("com.apple.CoreSimulator.SimRuntime.iOS-")
    }.sorted {
      $0.version.compare($1.version, options: .numeric) == .orderedDescending
    }
  }

  var models: [DeviceType] {
    var seen = Set<String>()
    return available.flatMap { $0.supportedDeviceTypes ?? [] }.filter {
      $0.id.hasPrefix("com.apple.CoreSimulator.SimDeviceType.") && seen.insert($0.id).inserted
    }
  }

  func compatible(with modelID: String) -> [Runtime] {
    available.filter { $0.supportedDeviceTypes?.contains { $0.id == modelID } == true }
  }

  func resolve(modelID: String, runtimeID: String?) throws -> Runtime {
    guard models.contains(where: { $0.id == modelID }),
      let runtime = compatible(with: modelID).first(where: {
        runtimeID == nil || $0.id == runtimeID
      })
    else { throw SimulatorError("No installed iOS runtime supports that selection.") }
    return runtime
  }
}

struct PendingProfile: Codable, Equatable, Sendable {
  let deviceSet: String
  let osVersion: String
  let desired: Set<String>
}

extension SwiftSimSlimBackend {
  func creationCatalog() async throws -> CreationCatalog {
    let result = try await runner.run(
      "/usr/bin/xcrun", ["simctl", "list", "runtimes", "-j"], log: false
    ).checked()
    return try JSONDecoder().decode(CreationCatalog.self, from: result.data)
  }

  func createDevice(
    modelID: String, runtimeID: String?, name: String, maximumSlim: Bool,
    save: @Sendable (ServiceStateBackup) async throws -> Void
  ) async throws -> RawDevice {
    let name = try Self.normalizedName(name)
    let catalog = try await creationCatalog()
    let runtime = try catalog.resolve(modelID: modelID, runtimeID: runtimeID)
    guard !maximumSlim || ServiceCatalog.supportsPersistence(runtime.version) else {
      throw SimulatorError("Maximum Slim requires iOS 18.5 or newer.")
    }
    guard let set = deviceSets.first else { throw SimulatorError("No simulator set configured.") }
    let existing = try await listRaw()
    try Task.checkCancellation()
    let args =
      ["simctl"] + (set.isEmpty ? [] : ["--set", set]) + ["create", name, modelID, runtime.id]
    let id = try await runner.run("/usr/bin/xcrun", args, timeout: 120).checked().text
    guard UUID(uuidString: id) != nil, !existing.contains(where: { $0.udid == id }) else {
      throw SimulatorError(
        "CoreSimulator did not return a new device UUID. Refresh the device list.")
    }
    do {
      let device = try await profileDevice(id)
      guard device.set == set, device.runtimeID == runtime.id, device.name == name,
        device.state == "Shutdown"
      else {
        throw SimulatorError("The new device does not match the requested configuration.")
      }
      if maximumSlim {
        try await prepareWithoutBoot(
          device: device, desired: ServiceCatalog.slimmable, expected: nil, save: save)
      }
      return device
    } catch {
      throw SimulatorError(
        "Created \(name) (\(id)), but preparation failed. The device was kept. \(error.localizedDescription)"
      )
    }
  }

  /// The plist is only a staging area. A subsequent live launchd read confirms the result.
  func prepareWithoutBoot(
    device: RawDevice, desired: Set<String>, expected: Set<String>?,
    read: @Sendable (String) throws -> Set<String> = { try DisabledStore.read(udid: $0) },
    save: @Sendable (ServiceStateBackup) async throws -> Void
  ) async throws {
    guard desired.isSubset(of: ServiceCatalog.configurable),
      ServiceCatalog.supportsPersistence(device.osVersion), device.state == "Shutdown"
    else { throw SimulatorError("Select a shut down simulator running iOS 18.5 or newer.") }
    func validate() async throws -> Set<String> {
      try Task.checkCancellation()
      let current = try await profileDevice(device.udid)
      guard current.set == device.set, current.runtimeID == device.runtimeID,
        current.state == "Shutdown"
      else {
        throw SimulatorError("The simulator changed since the preview. Refresh and try again.")
      }
      if let data = current.dataPath,
        FileManager.default.fileExists(atPath: data + "/Library/simslim/auto.json")
      {
        throw SimulatorError("Turn off simslim auto before applying an offline profile.")
      }
      return try read(device.udid)
    }

    let original = try await validate()
    if let expected,
      expected.intersection(ServiceCatalog.managed) != original.intersection(ServiceCatalog.managed)
    {
      throw SimulatorError("Offline settings changed. Review the profile again.")
    }
    let delta = ServiceCatalog.delta(current: original, desired: desired)
    guard !delta.disable.isEmpty || !delta.enable.isEmpty else { return }
    stage("Saving offline settings…", device)
    try await save(ServiceStateBackup(device: device, disabled: original, offline: true))
    guard try await validate() == original else {
      throw SimulatorError("Offline settings changed before the write. Review the profile again.")
    }
    try Task.checkCancellation()
    stage("Applying profile without booting…", device)
    try await writeOverrides(device.udid, desired)
  }
}
