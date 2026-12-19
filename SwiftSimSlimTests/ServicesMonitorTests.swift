import Foundation
import Testing

@testable import SwiftSimSlim

@Test func serviceMonitorHistoryMatchesLabelsAndKeepsStopTimes() throws {
  let list = "PID Status Label\n42 0 com.apple.chronod\n- 0 dormant\n51 0 other"
  let jobs = try ServiceSample.pids(list)
  #expect(jobs == ["com.apple.chronod": 42, "other": 51])
  #expect(throws: SimulatorError.self) { try ServiceSample.pids("invalid") }
  let rss = ServiceSample.rss("42 512\n51 1024\n- 99\n52 -1\n77 9223372036854775807")
  #expect(rss == [42: 524288, 51: 1_048_576])
  var history = ServiceHistory()
  let start = Date()
  history.update(.init(running: jobs, disabled: ["com.apple.chronod"], resident: rss, time: start))
  let before = history.rows(stops: [:])
  #expect(before.first?.id == "other")
  #expect(before.last?.disabled == true)
  let now = start.addingTimeInterval(5)
  history.update(.init(running: ["other": 70], disabled: [], resident: [:], time: now))
  let rows = history.rows(stops: ["com.apple.chronod": now])
  #expect(rows.first?.bytes == nil && rows.first?.pid == 70)
  #expect(rows.last?.lastSeen == start && rows.last?.pid == nil && rows.last?.stopped == now)
}

@Test func monitorRestrictsPIDLookupAndDiscardsRestartedProcess() async throws {
  actor Fixture {
    var lists = 0
    func run(_ path: String, _ args: [String], _ id: String) throws -> CommandResult {
      let text: String
      if path == "/bin/ps" {
        #expect(args == ["-o", "pid=,rss=", "-p", "22,43"])
        text = "22 500\n43 200\n99 700"
      } else {
        #expect(path == "/usr/bin/xcrun")
        switch args {
        case ["simctl", "--set", "testing", "list", "devices", "-j"]:
          text = """
            {"devices":{"com.apple.CoreSimulator.SimRuntime.iOS-27-3":[{"udid":"\(id)","state":"Booted","name":"Test"}]}}
            """
        case ["simctl", "--set", "testing", "spawn", id, "launchctl", "list"]:
          lists += 1
          text = "PID Status Label\n22 0 stable\n\(lists == 1 ? 43 : 99) 0 changed"
        case ["simctl", "--set", "testing", "spawn", id, "launchctl", "print-disabled", "system"]:
          text = "disabled services = {\n\"stable\" => disabled\n}"
        default: throw SimulatorError("Unexpected command")
        }
      }
      return .init(data: Data(text.utf8), errorData: Data(), status: 0)
    }
  }
  let fixture = Fixture()
  let id = UUID().uuidString
  let backend = SwiftSimSlimBackend(
    runner: .init(executor: { try await fixture.run($0, $1, id) }), deviceSets: ["testing"])
  let device = SimulatorDevice(
    udid: id, name: "Demo", state: "Booted", osVersion: "27.3", managedDisabled: nil,
    managedTotal: 0, statusError: nil, memory: nil, memoryError: nil, deviceSet: "testing")
  let sample = try await backend.serviceSample(for: device)
  #expect(sample.resident == [22: 512000])
  #expect(sample.disabled == ["stable"])
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["SWIFTSIMSLIM_MONITOR_UDID"] != nil))
func readOnlyMonitorOnExistingSimulator() async throws {
  let id = try #require(ProcessInfo.processInfo.environment["SWIFTSIMSLIM_MONITOR_UDID"])
  let backend = SwiftSimSlimBackend(deviceSets: [""])
  let raw = try await backend.find(id, set: "")
  try #require(raw.isBooted)
  let device = SimulatorDevice(
    udid: id, name: raw.name, state: raw.state, osVersion: raw.osVersion, managedDisabled: nil,
    managedTotal: 0, statusError: nil, memory: nil, memoryError: nil, deviceSet: raw.set)
  let sample = try await backend.serviceSample(for: device)
  #expect(!sample.running.isEmpty && !sample.resident.isEmpty)
  print("Monitor read: \(sample.running.count) running, \(sample.resident.count) RSS measurements.")
}

@Test func monitorShowsManagedServicesBeforeTheyRunOnlyAfterReadingState() {
  var history = ServiceHistory()
  #expect(history.rows(stops: [:], includeManaged: true).isEmpty)
  let label = ServiceCatalog.HighRisk.voiceOver.rawValue
  history.update(.init(running: [:], disabled: [label], resident: [:], time: Date()))
  let rows = history.rows(stops: [:], includeManaged: true)
  #expect(Set(rows.map(\.id)) == ServiceCatalog.managed)
  #expect(rows.filter(\.disabled).map(\.id) == [label])
  #expect(rows.allSatisfy { $0.pid == nil && $0.lastSeen == nil })
  #expect(history.rows(stops: [:]).isEmpty)
}
