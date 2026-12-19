import Foundation

struct ServiceSample: Sendable {
  let running: [String: Int]
  let disabled: Set<String>
  let resident: [Int: Int64]
  let time: Date

  static func pids(_ list: String) throws -> [String: Int] {
    _ = try LiveServiceJobs.loadedLabels(list)
    var result: [String: Int] = [:]
    for row in list.split(whereSeparator: \.isNewline).dropFirst() {
      let parts = row.split(whereSeparator: \.isWhitespace)
      if let pid = Int(parts[0]), pid > 0 {
        result[String(parts[2])] = pid
      }
    }
    return result
  }

  static func rss(_ output: String) -> [Int: Int64] {
    var result: [Int: Int64] = [:]
    for row in output.split(whereSeparator: \.isNewline) {
      let fields = row.split(whereSeparator: \.isWhitespace)
      guard fields.count == 2, let pid = Int(fields[0]), pid > 0,
        let kb = Int64(fields[1]), kb >= 0, kb <= Int64.max / 1024
      else { continue }
      result[pid] = kb * 1024
    }
    return result
  }
}

struct ServiceHistory {
  struct Row: Identifiable {
    let id: String
    let pid: Int?
    let bytes: Int64?
    let disabled: Bool
    let lastSeen: Date?
    let stopped: Date?
  }
  private(set) var sample: ServiceSample?
  private var seen: [String: Date] = [:]

  mutating func update(_ sample: ServiceSample) {
    self.sample = sample
    for label in sample.running.keys { seen[label] = sample.time }
  }

  func rows(stops: [String: Date], includeManaged: Bool = false) -> [Row] {
    var labels = Set(seen.keys).union(stops.keys)
    if includeManaged, sample != nil {
      labels.formUnion(ServiceCatalog.managed)
    }
    return labels.map { label in
      let pid = sample?.running[label]
      return Row(
        id: label, pid: pid, bytes: pid.flatMap { sample?.resident[$0] },
        disabled: sample?.disabled.contains(label) == true, lastSeen: seen[label],
        stopped: stops[label])
    }.sorted {
      if ($0.pid == nil) != ($1.pid == nil) { return $0.pid != nil }
      if $0.bytes != $1.bytes { return ($0.bytes ?? -1) > ($1.bytes ?? -1) }
      return $0.id < $1.id
    }
  }
}

extension SwiftSimSlimBackend {
  func serviceSample(for device: SimulatorDevice) async throws -> ServiceSample {
    guard let set = device.deviceSet, deviceSets.contains(set) else {
      throw SimulatorError("Unknown simulator device set.")
    }
    let raw = try await find(device.udid, set: set)
    guard raw.isBooted, raw.osVersion == device.osVersion else {
      throw SimulatorError("Simulator stopped or changed. Refresh the simulator list.")
    }
    func readJobs() async throws -> [String: Int] {
      let result = try await readLaunchd(raw, arguments: ["list"], log: false, retryDelays: [])
      return try ServiceSample.pids(result.text)
    }
    let first = try await readJobs()
    let ids = Set(first.values).sorted().map(String.init).joined(separator: ",")
    guard !ids.isEmpty else { throw SimulatorError("No running services reported.") }
    let memory = try await runner.run(
      "/bin/ps", ["-o", "pid=,rss=", "-p", ids], timeout: 5, log: false
    ).checked()
    let profile = try await disabled(raw, retryDelays: [])
    let current = try await readJobs()
    // Processes can exit or restart between listing launchd jobs and reading RSS.
    let stable = Set(current.compactMap { first[$0.key] == $0.value ? $0.value : nil })
    let rss = ServiceSample.rss(memory.text).filter { stable.contains($0.key) }
    return ServiceSample(running: current, disabled: profile, resident: rss, time: Date())
  }
}
