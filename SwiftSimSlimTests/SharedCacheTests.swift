import Foundation
import Testing

@testable import SwiftSimSlim

@Test func sharedCacheProbeReadsOnlyDirtyDataConstAndCachesByProcessLifetime() async throws {
  #expect(MemoryParser.cacheUnshared("848 KB 0 B 0 B 120 __DATA_CONST") == false)
  #expect(MemoryParser.cacheUnshared("16MB 0B 0B 120 __DATA_CONST") == false)
  #expect(MemoryParser.cacheUnshared("89 MB 0 B 0 B 1184 __DATA_CONST") == true)
  #expect(MemoryParser.cacheUnshared("89 MB 0 B 0 B 1184 __DATA_DIRTY") == nil)
  #expect(MemoryParser.cacheUnshared("unknown MB 0 B 0 B 1184 __DATA_CONST") == nil)
  actor Calls {
    var args: [[String]] = []
    func execute(_ path: String, _ arguments: [String]) -> CommandResult {
      #expect(path == "/usr/bin/footprint")
      args.append(arguments)
      return CommandResult(
        data: Data("89 MB 0 B 0 B 1 __DATA_CONST".utf8), errorData: Data(), status: 0)
    }
  }
  let calls = Calls()
  let runner = CommandRunner(executor: { await calls.execute($0, $1) })
  let probe = SharedCacheProbe()
  let device = RawDevice(
    udid: UUID().uuidString, name: "Test", state: "Booted", isAvailable: true, dataPath: nil)
  for root in [10, 10, 20] {
    let result = await probe.result(
      device: device, rootPID: root, sharingPID: root + 1, runner: runner)
    #expect(result == true)
  }
  #expect(await calls.args == [["-p", "11"], ["-p", "21"]])
}

@Test func residentMemoryUsesDeduplicatedSummaryAndKeepsOriginalFootprint() async throws {
  let first = RawDevice(
    udid: UUID().uuidString, name: "First", state: "Booted", isAvailable: true, dataPath: nil)
  let second = RawDevice(
    udid: UUID().uuidString, name: "Second", state: "Booted", isAvailable: true, dataPath: nil)
  let third = RawDevice(
    udid: UUID().uuidString, name: "Third", state: "Booted", isAvailable: true, dataPath: nil)
  let backend = SwiftSimSlimBackend(
    runner: CommandRunner(executor: { path, args in
      if path == "/usr/bin/pgrep" {
        let roots = [first.udid: 101, second.udid: 201, third.udid: 301]
        let id = try #require(args.last?.split(separator: "/").first)
        let root = try #require(roots[String(id)])
        return .init(data: Data("\(root)\n".utf8), errorData: Data(), status: 0)
      }
      #expect(path == "/usr/bin/footprint")
      let root = try #require(Int(args[2]))
      let file = try #require(args.last)
      #expect(
        args == ["-t", "-p", "\(root)", "--noCategories", "--swapped", "-f", "bytes", "-j", file])
      let report = """
        {"unit":"byte","errors":[],
         "summary":{"total":{"dirty":120,"swapped":\(root == 201 ? 121 : 80),"clean":32,"reclaimable":8}},
         "processes":[{"pid":\(root),"name":"\(root == 301 ? "another" : "launchd_sim")","auxiliary":{"phys_footprint":100}},
                      {"pid":\(root + 1),"name":"example","auxiliary":{"phys_footprint":35}}]}
        """
      try Data(report.utf8).write(to: URL(fileURLWithPath: file))
      return .init(data: Data(), errorData: Data(), status: 0)
    }), deviceSets: [""])
  let result = await backend.measurements([first, second, third])
  #expect(
    result.values[first.udid]
      == .init(
        processes: 2, bytes: 135, residentBytes: 80, compressedOrSwappedBytes: 80))
  #expect(result.values.count == 1)
  #expect(Set(result.errors.keys) == [second.udid, third.udid])

  let legacy = try JSONDecoder().decode(
    SimulatorMeasurement.self, from: Data(#"{"processes":2,"bytes":135}"#.utf8))
  #expect(legacy.residentText == "N/A" && legacy.compressedOrSwappedText == "N/A")
}

@Test func runtimeCacheRequiresPositiveEvidenceAndTargetsOneRuntime() async throws {
  let fixture = try Fixture()
  defer { fixture.remove() }
  let base = try fixture.directory("host")
  let root = try fixture.directory("runtime")
  let id = "com.apple.CoreSimulator.SimRuntime.iOS-27-3"
  let json = """
    {"runtimes":[{"identifier":"\(id)","isAvailable":true,"runtimeRoot":"\(root.path)","buildversion":"24C64"}]}
    """
  actor Updates {
    var calls: [[String]] = []
    func add(_ args: [String]) { calls.append(args) }
  }
  let updates = Updates()
  let runner = CommandRunner(executor: { path, args in
    let text: String
    if path == "/usr/bin/sw_vers" {
      text = "26C62\n"
    } else if args == ["simctl", "list", "runtimes", "-j"] {
      text = json
    } else {
      #expect(path == "/usr/bin/xcrun")
      await updates.add(args)
      text = ""
    }
    return .init(data: Data(text.utf8), errorData: Data(), status: 0)
  })
  let cache = RuntimeCache(runner: runner, bases: [base])
  let udid = UUID().uuidString
  #expect(try await cache.inspect([id])[id] == .unknown)
  await #expect(throws: SimulatorError.self) { try await cache.rebuild(id, udid: udid) }
  _ = try fixture.directory("host/26C62")
  #expect(try await cache.inspect([id])[id] == .missing)
  try await cache.rebuild(id, udid: udid)
  _ = try fixture.file("host/26C62/\(id).24C64/dyld_sim_shared_cache_arm64")
  #expect(try await cache.inspect([id])[id] == .local)
  _ = try fixture.file("runtime/System/Library/Caches/com.apple.dyld/dyld_sim_shared_cache_arm64")
  #expect(try await cache.inspect([id])[id] == .bundled)
  await #expect(throws: SimulatorError.self) { try await cache.rebuild(id, udid: udid) }
  await #expect(throws: SimulatorError.self) { try await cache.rebuild("--all", udid: udid) }
  #expect(await updates.calls == [["simctl", "runtime", "dyld_shared_cache", "update", id]])
}
