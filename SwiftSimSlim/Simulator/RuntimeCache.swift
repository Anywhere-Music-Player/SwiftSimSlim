import Foundation

enum RuntimeCacheStatus: String, Decodable, Sendable {
  case bundled = "Built into runtime"
  case local = "Built on this Mac"
  case missing = "Missing"
  case unknown = "Could not verify"
}

struct RuntimeCache {
  struct Image: Decodable {
    let identifier: String
    let runtimeRoot: String?
    let buildversion: String?
    let isAvailable: Bool
  }
  struct Inventory: Decodable { let runtimes: [Image] }

  let runner: CommandRunner
  var bases = [
    URL(fileURLWithPath: "/Library/Developer/CoreSimulator/Caches/dyld"),
    FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
      "Library/Developer/CoreSimulator/Caches/dyld"),
  ]

  private func containsCache(_ directory: URL) throws -> Bool {
    do {
      return try FileManager.default.contentsOfDirectory(atPath: directory.path).contains {
        $0.hasPrefix("dyld_sim_shared_cache_")
      }
    } catch CocoaError.fileReadNoSuchFile { return false }
  }

  func status(_ id: String, images: [Image], host: String) throws -> RuntimeCacheStatus {
    let matches = images.filter { $0.identifier == id && $0.isAvailable }
    guard !matches.isEmpty, !host.isEmpty else { return .unknown }
    var knownLayout = false
    for image in matches {
      guard let path = image.runtimeRoot, path.hasPrefix("/"),
        let build = image.buildversion, !build.isEmpty
      else { return .unknown }
      let root = URL(fileURLWithPath: path)
      try DiskStore.requireDirectory(root)
      if try containsCache(root.appendingPathComponent("System/Library/Caches/com.apple.dyld")) {
        return .bundled
      }
      for base in bases {
        let folder = base.appendingPathComponent(host)
        do {
          try DiskStore.requireDirectory(folder)
        } catch POSIXError.ENOENT { continue }
        knownLayout = true
        if try containsCache(folder.appendingPathComponent(id + "." + build)) { return .local }
      }
    }
    // An unfamiliar host layout cannot establish that a cache is missing.
    return knownLayout ? .missing : .unknown
  }

  func inspect(_ ids: Set<String>) async throws -> [String: RuntimeCacheStatus] {
    guard !ids.isEmpty else { return [:] }
    let list = try await runner.run(
      "/usr/bin/xcrun", ["simctl", "list", "runtimes", "-j"], timeout: 10, log: false
    ).checked()
    let images = try JSONDecoder().decode(Inventory.self, from: list.data).runtimes
    let host = try await runner.run(
      "/usr/bin/sw_vers", ["-buildVersion"], timeout: 5, log: false
    ).checked().text
    var result: [String: RuntimeCacheStatus] = [:]
    for id in ids {
      result[id] = (try? status(id, images: images, host: host)) ?? .unknown
    }
    return result
  }

  func rebuild(_ id: String, udid: String) async throws {
    guard id.hasPrefix("com.apple.CoreSimulator.SimRuntime.iOS-"),
      try await inspect([id])[id] == .missing
    else { throw SimulatorError("A missing shared cache could not be confirmed. Refresh RAM.") }
    _ = try await runner.run(
      "/usr/bin/xcrun", ["simctl", "runtime", "dyld_shared_cache", "update", id],
      timeout: 600, udid: udid
    ).checked()
  }
}
