import Foundation
import Testing

@testable import SwiftSimSlim

@Test func sharedCacheProbeReadsOnlyDirtyDataConstAndCachesByProcessLifetime() async throws {
  #expect(
    MemoryParser.sharingProcesses(
      "11 10 0 /some path/sharingd\n12 10 0 sharingd-helper\n22 20 0 sharingd") == [11, 22])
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
