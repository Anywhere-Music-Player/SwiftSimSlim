import Foundation
import Testing

@testable import SwiftSimSlim

private let idleLabel = "com.apple.siri.context.service"
private let idleJob = IdleServices.Job(label: idleLabel, pid: 42)
private let idleList = "PID Status Label\n42 0 \(idleLabel)\n- 0 com.apple.searchd\n88 0 unmanaged"
private let idleDescription = """
  user/501/\(idleLabel) = {
    active count = 0
    state = running
    pid = 42
  }
  """

@Test func idleChecksResetOnActivityPIDChangeAndSleep() throws {
  var tracker = IdleServices()
  let start = ContinuousClock.now
  func sample(_ seconds: Int, _ jobs: Set<IdleServices.Job>) -> [IdleServices.Job] {
    tracker.observe(jobs, at: start.advanced(by: .seconds(seconds)))
  }
  #expect(sample(0, [idleJob]).isEmpty)
  #expect(sample(15, []).isEmpty)
  #expect(sample(30, [idleJob]).isEmpty)
  #expect(sample(45, [.init(label: idleLabel, pid: 43)]).isEmpty)
  #expect(sample(60, [idleJob]).isEmpty)
  #expect(sample(120, [idleJob]).isEmpty)
  #expect(sample(135, [idleJob]).isEmpty)
  #expect(sample(150, [idleJob]) == [idleJob])
  #expect(sample(165, [idleJob]).isEmpty)
}

@Test func idleChecksExcludeAppsBusyJobsAndUnknownProcesses() throws {
  #expect(try IdleServices.candidates(idleList) == [idleJob])
  for label in [
    "com.apple.VoiceOverTouch", "com.apple.AccessibilityUIServer", "com.apple.testmanagerd",
    "com.apple.voiced", "com.apple.accessibility.axassetsd", "com.apple.nsurlsessiond",
  ] {
    #expect(try IdleServices.candidates("PID Status Label\n33 0 " + label).isEmpty)
  }
  #expect(try IdleServices.candidates(idleList + "\n22 0 UIKitApplication:org.test.App[1]").isEmpty)
  #expect(throws: SimulatorError.self) { try IdleServices.candidates("broken") }
  #expect(IdleServices.inactive(idleDescription, job: idleJob))
  for invalid in ["count = 4", "count = 10", "unknown"] {
    #expect(
      !IdleServices.inactive(
        idleDescription.replacingOccurrences(of: "count = 0", with: invalid), job: idleJob))
  }
  #expect(!IdleServices.inactive(idleDescription, job: .init(label: idleLabel, pid: 43)))
}

@Test func idleStopRevalidatesExactDeviceProfileAndPID() async throws {
  actor Host {
    var stopped = false
    var complete = false
    func enableFullProfile() { complete = true }
    func execute(_ args: [String], id: String) throws -> CommandResult {
      #expect(args.prefix(3) == ["simctl", "--set", "testing"])
      let text: String
      switch Array(args.dropFirst(3)) {
      case ["list", "devices", "-j"]:
        text = """
          {"devices":{"com.apple.CoreSimulator.SimRuntime.iOS-27-3":[{"udid":"\(id)","state":"Booted","name":"Test"}]}}
          """
      case ["spawn", id, "launchctl", "list"]:
        text = stopped ? "PID Status Label" : idleList
      case ["spawn", id, "launchctl", "print-disabled", "system"]:
        let labels = complete ? ServiceCatalog.slimmable : [idleLabel]
        text =
          "disabled services = {\n" + labels.map { "\"\($0)\" => disabled" }.joined(separator: "\n")
          + "\n}"
      case ["spawn", id, "launchctl", "print", "system/" + idleLabel]:
        text = idleDescription
      case ["spawn", id, "launchctl", "stop", idleLabel]:
        #expect(complete && !stopped)
        stopped = true
        text = ""
      default: throw SimulatorError("Unexpected command")
      }
      return .init(data: Data(text.utf8), errorData: Data(), status: 0)
    }
  }
  let id = UUID().uuidString
  let host = Host()
  let backend = SwiftSimSlimBackend(
    runner: CommandRunner(executor: { _, args in try await host.execute(args, id: id) }),
    deviceSets: ["testing"])
  let device = try await backend.find(id, set: "testing")
  #expect(try await !backend.stopIdleJob(idleJob, device: device))
  await host.enableFullProfile()
  #expect(try await !backend.stopIdleJob(.init(label: idleLabel, pid: 43), device: device))
  #expect(try await !backend.stopIdleJob(.init(label: "unmanaged", pid: 88), device: device))
  #expect(try await backend.stopIdleJob(idleJob, device: device))
  #expect(await host.stopped)
}

@Test @MainActor func idleMonitoringPersistsPerDeviceAndSet() throws {
  let suite = "IdleTests-" + UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let app = AppModel(deviceSets: [], defaults: defaults)
  let device = SimulatorDevice(
    udid: UUID().uuidString, name: "Test", state: "Shutdown",
    osVersion: "27.3", managedDisabled: nil, managedTotal: ServiceCatalog.slimmable.count,
    statusError: nil, memory: nil, memoryError: nil, deviceSet: "")
  var other = device
  other.deviceSet = "testing"
  #expect(!app.monitorsIdleServices(device))
  #expect(app.prefersIdleMonitoring(device))
  app.setIdleMonitoring(true, for: device)
  #expect(app.monitorsIdleServices(device))
  #expect(!app.monitorsIdleServices(other))
  let reopened = AppModel(deviceSets: [], defaults: defaults)
  #expect(reopened.monitorsIdleServices(device))
  reopened.setIdleMonitoring(false, for: device)
  let off = AppModel(deviceSets: [], defaults: defaults)
  #expect(!off.monitorsIdleServices(device))
  #expect(!off.prefersIdleMonitoring(device))
  #expect(off.prefersIdleMonitoring(other))
}

@Test @MainActor func cloneKeepsIndependentIdlePreferences() throws {
  let suite = "IdleClone-" + UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  func fixture() -> SimulatorDevice {
    SimulatorDevice(
      udid: UUID().uuidString, name: "Test", state: "Shutdown",
      osVersion: "27.3", managedDisabled: nil, managedTotal: ServiceCatalog.slimmable.count,
      statusError: nil, memory: nil, memoryError: nil, deviceSet: "testing")
  }
  let app = AppModel(deviceSets: [], defaults: defaults)
  let source = fixture()
  let enabled = fixture()
  let optedOut = fixture()
  let fresh = fixture()
  app.copyIdleSettings(from: source, to: fresh.udid)
  app.setIdleMonitoring(true, for: source)
  app.copyIdleSettings(from: source, to: enabled.udid)
  app.setIdleMonitoring(false, for: source)
  app.copyIdleSettings(from: source, to: optedOut.udid)
  let reopened = AppModel(deviceSets: [], defaults: defaults)
  #expect(reopened.monitorsIdleServices(enabled))
  #expect(!reopened.monitorsIdleServices(optedOut))
  #expect(!reopened.prefersIdleMonitoring(optedOut))
  #expect(!reopened.monitorsIdleServices(fresh))
  #expect(reopened.prefersIdleMonitoring(fresh))
}
