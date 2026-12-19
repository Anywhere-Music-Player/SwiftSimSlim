import Foundation

/// Full Slim keeps its disabled profile. Only a still-running, disabled job is eligible.
struct IdleServices {
  struct Job: Hashable, Sendable {
    let label: String
    let pid: Int
  }
  private var since: [Job: ContinuousClock.Instant] = [:]
  private var previous: ContinuousClock.Instant?

  mutating func observe(
    _ idle: Set<Job>, at now: ContinuousClock.Instant, delay: Duration = .seconds(30)
  ) -> [Job] {
    // A suspended Mac or a blocked probe is not evidence of continuous inactivity.
    if let previous, previous.duration(to: now) > .seconds(25) { since.removeAll() }
    previous = now
    since = since.filter { idle.contains($0.key) }
    var due: [Job] = []
    for job in idle {
      if let start = since[job], start.duration(to: now) >= delay {
        due.append(job)
        since.removeValue(forKey: job)
      } else if since[job] == nil {
        since[job] = now
      }
    }
    return due.sorted { $0.label < $1.label }
  }

  fileprivate static func canStop(_ label: String) -> Bool {
    // A suspended app can have an active transfer even when launchd reports no clients.
    label != ServiceCatalog.backgroundTransfers && ServiceCatalog.slimmable.contains(label)
      && !ServiceCatalog.compatibility.contains(label)
  }

  static func candidates(_ output: String) throws -> Set<Job> {
    _ = try LiveServiceJobs.loadedLabels(output)
    var jobs: Set<Job> = []
    for line in output.split(whereSeparator: \.isNewline).dropFirst() {
      let fields = line.split(whereSeparator: \.isWhitespace)
      guard let pid = Int(fields[0]), pid > 0 else { continue }
      let label = String(fields[2])
      if label.hasPrefix("UIKitApplication:") && !label.hasPrefix("UIKitApplication:com.apple.") {
        return []
      }
      if canStop(label) {
        jobs.insert(Job(label: label, pid: pid))
      }
    }
    return jobs
  }

  static func inactive(_ text: String, job: Job) -> Bool {
    let lines = text.split(whereSeparator: \.isNewline)
    guard let header = lines.first, header.hasSuffix("/" + job.label + " = {"),
      lines.last == "}"
    else { return false }
    let fields = lines.dropFirst().prefix { !$0.contains("{") }.map {
      $0.trimmingCharacters(in: .whitespaces)
    }
    return fields.contains("active count = 0") && fields.contains("state = running")
      && lines.contains { $0.trimmingCharacters(in: .whitespaces) == "pid = \(job.pid)" }
  }
}

extension SwiftSimSlimBackend {
  func idleJobs(for device: RawDevice) async throws -> Set<IdleServices.Job> {
    let list = try await readLaunchd(device, arguments: ["list"], log: false, retryDelays: [])
    let candidates = try IdleServices.candidates(list.text)
    guard !candidates.isEmpty else { return [] }
    let profile = try await disabled(device, retryDelays: [])
    guard profile.isSuperset(of: ServiceCatalog.slimmable) else { return [] }
    var idle: Set<IdleServices.Job> = []
    for job in candidates {
      try Task.checkCancellation()
      let output = try await readLaunchd(
        device, arguments: ["print", "system/" + job.label], log: false, retryDelays: [])
      if IdleServices.inactive(output.text, job: job) { idle.insert(job) }
    }
    return idle
  }

  func stopIdleJob(_ job: IdleServices.Job, device: RawDevice) async throws -> Bool {
    guard IdleServices.canStop(job.label), device.isBooted,
      deviceSets.contains(device.set)
    else { return false }
    let current = try await find(device.udid, set: device.set)
    guard current.isBooted, current.runtimeID == device.runtimeID,
      current.dataPath == device.dataPath,
      try await idleJobs(for: current).contains(job)
    else { return false }
    try Task.checkCancellation()
    try await simctl(current, ["spawn", current.udid, "launchctl", "stop", job.label])
    let list = try await readLaunchd(current, arguments: ["list"], log: false, retryDelays: [])
    _ = try LiveServiceJobs.loadedLabels(list.text)
    return !list.text.split(whereSeparator: \.isNewline).contains { line in
      let fields = line.split(whereSeparator: \.isWhitespace)
      return fields.count == 3 && fields[2] == job.label && fields[0] != "-"
    }
  }
}
