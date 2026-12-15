import Foundation

extension SwiftSimSlimBackend {
  func measure(udid: String) async throws -> SimulatorMeasurement {
    let device = try await find(udid)
    let result = await measurements([device])
    guard let value = result.values[udid] else {
      throw SimulatorError(result.errors[udid] ?? "Could not measure simulator memory.")
    }
    return value
  }
  func measurements(_ devices: [RawDevice]) async -> (
    values: [String: SimulatorMeasurement], errors: [String: String]
  ) {
    guard !devices.isEmpty else { return ([:], [:]) }
    var values: [String: SimulatorMeasurement] = [:]
    var errors: [String: String] = [:]
    let ids = Set(devices.map(\.runtimeID).filter { !$0.isEmpty })
    async let cacheStates = try? RuntimeCache(runner: runner).inspect(ids)
    for device in devices {
      do {
        let output = try await runner.run(
          "/usr/bin/pgrep", ["-f", device.udid + "/data/var/run/launchd_bootstrap"], log: false
        ).checked()
        guard let root = Int(output.text), root > 0 else {
          throw SimulatorError("Could not identify the simulator process.")
        }
        let report = try await memoryReport(rootPID: root)
        var measurement = try report.measurement(rootPID: root)
        if let pid = report.processes.filter({ $0.name == "sharingd" }).map(\.pid).min() {
          measurement.sharedCacheUnshared = await sharedCacheProbe.result(
            device: device, rootPID: root, sharingPID: pid, runner: runner)
        }
        values[device.udid] = measurement
      } catch { errors[device.udid] = error.localizedDescription }
    }
    if let states = await cacheStates {
      for device in devices { values[device.udid]?.runtimeCache = states[device.runtimeID] }
    }
    return (values, errors)
  }

  private func memoryReport(rootPID: Int) async throws -> FootprintReport {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
      "SwiftSimSlim-memory-" + UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(
      at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appendingPathComponent("footprint.json")
    _ = try await runner.run(
      "/usr/bin/footprint",
      ["-t", "-p", String(rootPID), "--noCategories", "--swapped", "-f", "bytes", "-j", file.path],
      timeout: 15, log: false
    ).checked()
    return try JSONDecoder().decode(FootprintReport.self, from: Data(contentsOf: file))
  }

  func diskSize(udid: String) async throws -> SimulatorDiskMeasurement {
    let device = try await find(udid)
    let root = try DiskStore.dataDirectory(device)
    let bytes = try await Task.detached(priority: .utility) { try DiskStore.allocatedSize(root) }
      .value
    return .init(bytes: bytes)
  }
}

/// The summary counts pages mapped by several processes in this tree once.
struct FootprintReport: Decodable {
  struct Process: Decodable {
    struct Auxiliary: Decodable {
      let physFootprint: Int64

      enum CodingKeys: String, CodingKey {
        case physFootprint = "phys_footprint"
      }
    }

    let name: String
    let pid: Int
    let auxiliary: Auxiliary
  }

  struct Summary: Decodable {
    struct Total: Decodable {
      let dirty, swapped, clean, reclaimable: Int64
    }

    let total: Total
  }

  let unit: String
  let processes: [Process]
  let summary: Summary
  let errors: [String]

  func measurement(rootPID: Int) throws -> SimulatorMeasurement {
    let total = summary.total
    guard unit == "byte", errors.isEmpty,
      processes.contains(where: { $0.pid == rootPID && $0.name == "launchd_sim" }),
      total.swapped >= 0, total.dirty >= total.swapped
    else { throw SimulatorError("Incomplete simulator memory report.") }

    func sum(_ a: Int64, _ b: Int64) throws -> Int64 {
      let (value, overflow) = a.addingReportingOverflow(b)
      guard b >= 0, !overflow else { throw SimulatorError("Invalid simulator memory counters.") }
      return value
    }
    let resident = try sum(sum(total.dirty - total.swapped, total.clean), total.reclaimable)
    let footprint = try processes.reduce(Int64(0)) { try sum($0, $1.auxiliary.physFootprint) }
    return .init(
      processes: processes.count, bytes: footprint, residentBytes: resident,
      compressedOrSwappedBytes: total.swapped)
  }
}

enum MemoryParser {
  static func cacheUnshared(_ output: String) -> Bool? {
    for line in output.split(separator: "\n") {
      let fields = line.split(whereSeparator: \.isWhitespace)
      guard fields.count >= 5, fields.last == "__DATA_CONST" else { continue }
      let number = fields[0].prefix { $0.isNumber || $0 == "." }
      guard let value = Double(number), value.isFinite else { return nil }
      let suffix = fields[0].dropFirst(number.count)
      let unit = suffix.isEmpty ? fields[1] : suffix
      let units: [Substring: Double] = ["B": 1, "KB": 1024, "MB": 1_048_576, "GB": 1_073_741_824]
      guard let multiplier = units[unit] else { return nil }
      return value * multiplier > 16 * 1_048_576
    }
    return nil
  }
}

/// Reuse the diagnosis across automatic and manual RAM refreshes for this process lifetime.
actor SharedCacheProbe {
  private struct Entry {
    let root: Int
    let sharing: Int
    let result: Task<Bool?, Never>
  }
  private var entries: [String: Entry] = [:]

  func result(device: RawDevice, rootPID: Int, sharingPID: Int, runner: CommandRunner) async
    -> Bool?
  {
    let key = device.set + "/" + device.udid
    if let entry = entries[key], entry.root == rootPID, entry.sharing == sharingPID {
      return await entry.result.value
    }
    let probe = Task {
      let result = try? await runner.run(
        "/usr/bin/footprint", ["-p", String(sharingPID)],
        timeout: 5, log: false
      ).checked()
      return result.flatMap { MemoryParser.cacheUnshared($0.text) }
    }
    entries[key] = Entry(root: rootPID, sharing: sharingPID, result: probe)
    return await probe.value
  }
}
