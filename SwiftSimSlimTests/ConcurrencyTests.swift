import Foundation
import Testing

@testable import SwiftSimSlim

private func device(_ number: Int, booted: Bool = false) -> SimulatorDevice {
  .init(
    udid: String(format: "00000000-0000-0000-0000-%012d", number), name: "Fixture \(number)",
    state: booted ? "Booted" : "Shutdown", osVersion: "26.5", managedDisabled: 0,
    managedTotal: ServiceCatalog.slimmable.count, statusError: nil, memory: nil, memoryError: nil)
}

@MainActor
private func eventually(_ condition: @MainActor () async -> Bool) async -> Bool {
  for _ in 0..<2000 {
    if await condition() { return true }
    try? await Task.sleep(for: .milliseconds(1))
  }
  return false
}

private actor Gate {
  private var open = false
  private var continuations: [CheckedContinuation<Void, Never>] = []
  func wait() async {
    if open { return }
    await withCheckedContinuation { continuations.append($0) }
  }
  func release() {
    open = true
    for continuation in continuations { continuation.resume() }
    continuations.removeAll()
  }
}

@Test @MainActor func heavyOperationsQueueWithoutBlockingOtherDevices() async throws {
  let queue = OperationCoordinator(heavyLimit: 2)
  let tickets = try queue.reserve([device(1), device(2), device(3)], action: .boot)
  try await queue.acquire(tickets[0])
  try await queue.acquire(tickets[1])
  let waiting = Task { try await queue.acquire(tickets[2]) }
  #expect(queue.runningCount == 2)
  #expect(queue.queuedCount == 1)
  #expect(queue.entries[device(3).udid]?.stage.hasPrefix("Queued") == true)
  let light = try #require(queue.reserve([device(4)], action: .rename("Other")).first)
  try await queue.acquire(light)
  #expect(queue.runningCount == 3)
  queue.finish(tickets[0])
  try await waiting.value
  #expect(queue.entries[device(3).udid]?.started != nil)
  for ticket in tickets { queue.finish(ticket) }
  queue.finish(light)
  #expect(queue.entries.isEmpty)
}

@Test @MainActor func overlappingBatchesAreRejectedAtomicallyAndLateEventsAreIgnored() async throws
{
  let queue = OperationCoordinator()
  let old = try #require(queue.reserve([device(1)], action: .boot).first)
  #expect(throws: SimulatorError.self) {
    try queue.reserve([device(2), device(1)], action: .delete)
  }
  #expect(queue.entries[device(2).udid] == nil)
  try await queue.acquire(old)
  queue.finish(old)
  let next = try #require(queue.reserve([device(1)], action: .shutdown).first)
  try await queue.acquire(next)
  queue.update("Late old output", for: old)
  queue.finish(old)
  #expect(queue.entries[device(1).udid]?.ticket.id == next.id)
  #expect(queue.entries[device(1).udid]?.stage == SimulatorAction.shutdown.title)
  queue.finish(next)
}

@Test @MainActor func cancellingQueuedWorkReleasesOnlyItsDevice() async throws {
  let queue = OperationCoordinator(heavyLimit: 1)
  let tickets = try queue.reserve([device(1), device(2)], action: .boot)
  try await queue.acquire(tickets[0])
  let waiting = Task {
    defer { queue.finish(tickets[1]) }
    try await queue.acquire(tickets[1])
  }
  await Task.yield()
  waiting.cancel()
  await #expect(throws: CancellationError.self) { try await waiting.value }
  #expect(queue.entries[device(2).udid] == nil)
  #expect(queue.entries[device(1).udid]?.started != nil)
  queue.finish(tickets[0])
  let next = try #require(queue.reserve([device(2)], action: .boot).first)
  try await queue.acquire(next)
  queue.finish(next)
  #expect(queue.entries.isEmpty)
}

/// Only synthetic simctl replies. No command is passed to the operating system.
private actor ParallelSimulator {
  var devices: [String: SimulatorDevice]
  var states: [String: String]
  var disabled: [String: Set<String>] = [:]
  var commands: [[String]] = []
  var renameGates: [String: Gate] = [:]
  var bootGates: [String: Gate] = [:]
  var failedBoots: Set<String> = []
  var shutdownGate: Gate?
  func holdShutdown(_ gate: Gate) { shutdownGate = gate }
  var nextListGate: Gate?
  var heldLists = 0
  var failedService: (String, String)?
  var serviceCalls: [String: Int] = [:]
  var serviceGate: Gate?
  var enteredServiceDevices: Set<String> = []
  init(_ fixtures: [SimulatorDevice]) {
    devices = Dictionary(uniqueKeysWithValues: fixtures.map { ($0.udid, $0) })
    states = Dictionary(uniqueKeysWithValues: fixtures.map { ($0.udid, $0.state) })
  }
  func writeOverrides(_ id: String, _ desired: Set<String>) { disabled[id] = desired }
  func failService(_ id: String, _ label: String, gate: Gate) {
    failedService = (id, label)
    serviceGate = gate
  }
  func holdRename(_ id: String, gate: Gate) { renameGates[id] = gate }
  func holdBoot(_ id: String, gate: Gate, fail: Bool = false) {
    bootGates[id] = gate
    if fail { failedBoots.insert(id) }
  }
  func holdList(_ gate: Gate) { nextListGate = gate }
  func add(_ fixture: SimulatorDevice) {
    devices[fixture.udid] = fixture
    states[fixture.udid] = fixture.state
  }
  func execute(_ executable: String, _ args: [String]) async throws -> CommandResult {
    try Task.checkCancellation()
    commands.append(args)
    var output = ""
    if args.contains("list") {
      let rows: [[String: Any]] = devices.values.map {
        [
          "udid": $0.udid, "name": $0.name, "state": states[$0.udid] ?? "Shutdown",
          "isAvailable": true,
        ]
      }
      let data = try JSONSerialization.data(withJSONObject: [
        "devices": ["com.apple.CoreSimulator.SimRuntime.iOS-26-5": rows]
      ])
      if let gate = nextListGate {
        nextListGate = nil
        heldLists += 1
        await gate.wait()
      }
      return .init(data: data, errorData: Data(), status: 0)
    }
    if let id = args.first(where: { devices[$0] != nil }) {
      if args.contains("disable"), let label = args.last {
        let key = id + ":" + String(label.dropFirst(7))
        serviceCalls[key, default: 0] += 1
        enteredServiceDevices.insert(id)
        if let serviceGate { await serviceGate.wait() }
        if let failedService, failedService.0 == id, label == "system/" + failedService.1 {
          throw SimulatorError("Injected mid-batch failure")
        }
      }
      if args.contains("rename"), let gate = renameGates[id] { await gate.wait() }
      if args.contains("delete") {
        devices.removeValue(forKey: id)
        states.removeValue(forKey: id)
      }
      if args.contains("boot") {
        if let gate = bootGates[id] { await gate.wait() }
        if failedBoots.contains(id) { throw SimulatorError("Injected boot failure") }
        states[id] = "Booted"
      }
      if args.contains("shutdown") {
        if let shutdownGate { await shutdownGate.wait() }
        try Task.checkCancellation()
        states[id] = "Shutdown"
      }
      if args.contains("disable"), let label = args.last {
        disabled[id, default: []].insert(String(label.dropFirst(7)))
      }
      if args.contains("enable"), let label = args.last {
        disabled[id, default: []].remove(String(label.dropFirst(7)))
      }
      if args.contains("print-disabled") {
        output =
          "disabled services = {\n"
          + (disabled[id] ?? []).sorted().map { "\"\($0)\" => disabled" }.joined(separator: "\n")
          + "\n}"
      }
    }
    return .init(data: Data(output.utf8), errorData: Data(), status: 0)
  }
}

@MainActor
private func model(_ fake: ParallelSimulator) -> AppModel {
  AppModel(
    deviceSets: ["/synthetic-test-set"],
    runner: CommandRunner(executor: { try await fake.execute($0, $1) }),
    defaults: UserDefaults(suiteName: "SwiftSimSlim-Concurrency-\(UUID())")!,
    automaticallyMeasureDisk: false,
    backupStore: ServiceBackupStore(
      directory: FileManager.default.temporaryDirectory.appendingPathComponent(
        "SwiftSimSlim-fixture-\(UUID())")),
    writeOverrides: { await fake.writeOverrides($0, $1) })
}

@Test @MainActor func powerSelectionTargetsOnlySelectedDevicesInTheRequestedState() async throws {
  let a = device(1, booted: true)
  let b = device(2, booted: true)
  let c = device(3)
  let other = device(4, booted: true)
  let fake = ParallelSimulator([a, b, c, other])
  let app = model(fake)
  await app.load()
  app.clearSelection()
  let empty = AppModel.PowerSelection(app.selectedDevices)
  #expect(empty.toBoot.isEmpty && empty.toShutDown.isEmpty)

  app.select([a.udid, b.udid])
  let running = AppModel.PowerSelection(app.selectedDevices)
  #expect(!running.isMixed && running.toBoot.isEmpty)
  #expect(app.operations.canReserve(running.toShutDown))
  #expect(Set(running.toShutDown.map(\.udid)) == [a.udid, b.udid])

  app.select([a.udid, b.udid, c.udid])
  let mixed = AppModel.PowerSelection(app.selectedDevices)
  #expect(mixed.isMixed)
  #expect(mixed.toBoot.map(\.udid) == [c.udid])
  #expect(mixed.toShutDown == running.toShutDown)
  let ticket = try #require(app.operations.reserve([a], action: .analyze).first)
  #expect(!app.operations.canReserve(mixed.toShutDown))
  #expect(app.operations.canReserve(mixed.toBoot))
  app.operations.finish(ticket)

  await app.shutdownSimulators(mixed.toShutDown)
  let stopped = AppModel.PowerSelection(app.selectedDevices)
  #expect(stopped.toShutDown.isEmpty && stopped.toBoot.count == 3)
  #expect(await fake.states[other.udid] == "Booted")
  await app.bootSimulators(stopped.toBoot)
  #expect(app.selectedDevices.filter(\.isBooted).count == 3)
  let commands = await fake.commands
  #expect(commands.filter { $0.contains("shutdown") }.count == 2)
  #expect(commands.filter { $0.contains("boot") }.count == 3)
  #expect(app.operations.entries.isEmpty)
}

@Test @MainActor func changingParallelismResumesWaitersAndLetsRunningOperationsFinish() async throws
{
  let app = model(ParallelSimulator([]))
  app.settings.parallelOperations = 1
  let queue = app.operations
  let tickets = try queue.reserve([device(1), device(2), device(3)], action: .boot)
  defer { for ticket in tickets { queue.finish(ticket) } }
  try await queue.acquire(tickets[0])
  let second = Task { try await queue.acquire(tickets[1]) }
  #expect(await eventually { queue.waitingCount == 1 })
  app.settings.parallelOperations = 2
  try #require(await eventually { queue.runningCount == 2 })
  try await second.value
  app.settings.parallelOperations = 1
  let third = Task { try await queue.acquire(tickets[2]) }
  #expect(await eventually { queue.waitingCount == 1 })
  #expect(queue.runningCount == 2)
  queue.finish(tickets[0])
  #expect(queue.runningCount == 1 && queue.queuedCount == 1)
  queue.finish(tickets[1])
  try await third.value
  #expect(queue.runningCount == 1 && queue.queuedCount == 0)
}

@Test @MainActor func anotherDeviceRemainsUsableAndBatchesHaveIndependentProgress() async throws {
  let a = device(1)
  let b = device(2)
  let fake = ParallelSimulator([a, b])
  let firstGate = Gate()
  let secondGate = Gate()
  await fake.holdRename(a.udid, gate: firstGate)
  await fake.holdRename(b.udid, gate: secondGate)
  defer {
    Task {
      await firstGate.release()
      await secondGate.release()
    }
  }
  let app = model(fake)
  await app.load()
  app.select([a.udid])
  let first = Task { await app.renameSimulator(a, to: "First") }
  #expect(await eventually { app.isOperating(a) })
  app.select([b.udid])
  #expect(app.canOperateOnSelection)
  let second = Task { await app.renameSimulator(b, to: "Second") }
  // A batch is registered before its device acquires a running slot.
  #expect(await eventually { app.batches.count == 2 && app.operations.runningCount == 2 })
  let batches = Set(app.batches.map(\.id))
  // The same device cannot start a second operation, even through a direct model call.
  await app.renameSimulator(a, to: "Conflict")
  #expect(await fake.commands.filter { $0.contains("Conflict") }.isEmpty)
  app.keptCategoryIDs = ["store"]
  await secondGate.release()
  await second.value
  #expect(app.isOperating(a))
  #expect(!app.isOperating(b))
  #expect(app.batches.count == 1)
  #expect(Set(app.batches.map(\.id)).isSubset(of: batches))
  #expect(app.selectedUDIDs == [b.udid])
  await firstGate.release()
  await first.value
  #expect(app.selectedUDIDs == [b.udid])
  #expect(app.batches.isEmpty && app.operations.entries.isEmpty)
}

@Test @MainActor func queuedProfilesKeepTheirSettingsAndCacheCounts() async throws {
  let a = device(1, booted: true)
  let b = device(2, booted: true)
  let fake = ParallelSimulator([a, b])
  let app = model(fake)
  await app.load()
  let keep = ServiceCatalog.slimmable.subtracting(ServiceCatalog.slimmable.sorted().prefix(2))
  app.keptServiceLabels = keep
  app.preserveBootState = true
  let blockers = try app.operations.reserve([device(3), device(4)], action: .boot)
  for ticket in blockers { try await app.operations.acquire(ticket) }
  let operation = Task { await app.applyProfile(to: [a, b]) }
  #expect(await eventually { app.operations.queuedCount == 2 })
  app.keptServiceLabels = ServiceCatalog.slimmable
  app.keptCategoryIDs = ["store"]
  app.preserveBootState = false
  for fixture in [a, b] {
    if case .slim(let snapshot) = app.operations.entries[fixture.udid]?.ticket.action {
      #expect(snapshot.labels == keep)
      #expect(snapshot.categories.isEmpty)
      #expect(snapshot.preserveBootState)
      #expect(snapshot.disabledCount == 2)
    } else {
      Issue.record("Queued profile missing")
    }
  }
  for ticket in blockers { app.operations.finish(ticket) }
  await operation.value
  #expect(await fake.disabled[a.udid]?.count == 2)
  #expect(await fake.disabled[b.udid]?.count == 2)
  #expect(app.operations.entries.isEmpty)
  #expect(app.activity.allSatisfy { $0.level != .failure })
  for fixture in app.devices {
    #expect(
      app.slimState(for: fixture) == .partial(disabled: 2, total: ServiceCatalog.slimmable.count))
  }
}

@Test @MainActor func refreshStartedBeforeDeletionCannotRestoreADeletedRow() async throws {
  let a = device(1)
  let b = device(2)
  let fake = ParallelSimulator([a, b])
  let app = model(fake)
  await app.load()
  app.select([a.udid, b.udid])
  let gate = Gate()
  await fake.holdList(gate)
  defer { Task { await gate.release() } }
  let refresh = Task { await app.refresh() }
  #expect(await eventually { await fake.heldLists == 1 })
  await app.deleteSimulators([a])
  #expect(!app.devices.contains { $0.udid == a.udid })
  await gate.release()
  await refresh.value
  #expect(app.devices.map(\.udid) == [b.udid])
  #expect(app.selectedUDIDs == [b.udid])
}

@Test @MainActor func unfinishedClonesStayHiddenDuringUnrelatedRefreshes() async throws {
  let a = device(1)
  let clone = device(2)
  let fake = ParallelSimulator([a])
  let app = model(fake)
  await app.load()
  let ticket = try #require(app.operations.reserve([a], action: .clone("Copy")).first)
  try await app.operations.acquire(ticket)
  await fake.add(clone)
  await app.refresh()
  #expect(app.devices.map(\.udid) == [a.udid])
  app.operations.finish(ticket)
  await app.refresh()
  #expect(Set(app.devices.map(\.udid)) == [a.udid, clone.udid])
}

@Test @MainActor func failedOperationFreesAHeavySlotWhileAnotherDeviceKeepsRunning() async throws {
  let a = device(1)
  let b = device(2)
  let c = device(3)
  let fake = ParallelSimulator([a, b, c])
  let first = Gate()
  let second = Gate()
  await fake.holdBoot(a.udid, gate: first, fail: true)
  await fake.holdBoot(b.udid, gate: second)
  defer {
    Task {
      await first.release()
      await second.release()
    }
  }
  let app = model(fake)
  await app.load()
  let failed = Task { await app.bootSimulators([a]) }
  let held = Task { await app.bootSimulators([b]) }
  #expect(await eventually { app.operations.runningCount == 2 })
  let queued = Task { await app.bootSimulators([c]) }
  #expect(await eventually { app.operations.queuedCount == 1 })
  await first.release()
  await failed.value
  await queued.value
  #expect(app.isOperating(b))
  #expect(!app.isOperating(c))
  #expect(await fake.states[c.udid] == "Booted")
  #expect(
    app.activity.contains { $0.level == .failure && $0.message.contains("Injected boot failure") })
  #expect(app.presentedError == nil)
  await second.release()
  await held.value
  #expect(app.operations.entries.isEmpty)
}

@Test @MainActor func automaticDiskAnalysisDoesNotCancelItselfWhenReservingADevice() async throws {
  let a = device(1)
  let app = model(ParallelSimulator([a]))
  await app.load()
  app.select([a.udid])
  let before = app.diskAnalysisRequestID
  let analysis = try #require(app.operations.reserve([a], action: .analyze).first)
  #expect(app.diskAnalysisRequestID == before)
  app.operations.finish(analysis)
  let mutation = try #require(app.operations.reserve([a], action: .boot).first)
  #expect(app.diskAnalysisRequestID != before)
  app.operations.finish(mutation)
  #expect(app.diskAnalysisRequestID == before)
}

@Test @MainActor func concurrentProfilesIsolateMidBatchFailureRetryAndSavedRestore() async throws {
  let a = device(1, booted: true)
  let b = device(2, booted: true)
  let fake = ParallelSimulator([a, b])
  let labels = Array(ServiceCatalog.slimmable.sorted().prefix(14))
  let desired = Set(labels.dropFirst())
  let gate = Gate()
  defer { Task { await gate.release() } }
  await fake.writeOverrides(a.udid, [labels[0]])
  await fake.writeOverrides(b.udid, [labels[0]])
  await fake.failService(a.udid, labels[8], gate: gate)
  let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: root) }
  let app = AppModel(
    deviceSets: ["/synthetic-test-set"],
    runner: CommandRunner(executor: { try await fake.execute($0, $1) }),
    defaults: UserDefaults(suiteName: "SwiftSimSlim-Failure-\(UUID())")!,
    automaticallyMeasureDisk: false,
    backupStore: ServiceBackupStore(directory: root),
    writeOverrides: { _, _ in throw SimulatorError("Force command fallback") })
  await app.load()
  app.keptServiceLabels = ServiceCatalog.slimmable.subtracting(desired)
  let apply = Task { await app.applyProfile(to: [a, b]) }
  #expect(await eventually { await fake.enteredServiceDevices.count == 2 })
  #expect(app.operations.runningCount == 2)
  await gate.release()
  await apply.value
  #expect(app.operations.entries.isEmpty)
  #expect(app.batches.isEmpty)
  #expect(await fake.disabled[a.udid] == desired.subtracting([labels[8]]))
  #expect(await fake.disabled[b.udid] == desired)
  #expect(app.serviceBackups[a.udid]?.disabled == [labels[0]])
  #expect(app.serviceBackups[b.udid]?.disabled == [labels[0]])
  let calls = await fake.serviceCalls
  #expect(calls[a.udid + ":" + labels[8]] == 3)
  #expect(calls.filter { $0.key != a.udid + ":" + labels[8] }.values.allSatisfy { $0 == 1 })
  #expect(
    await eventually {
      app.commandLog.contains { $0.contains(a.udid) && $0.contains("FAILED disable " + labels[8]) }
    })
  #expect(
    app.commandLog.contains { $0.contains(a.udid) && $0.contains("Retrying 1 failed services") })
  #expect(app.commandLog.contains { $0.contains(b.udid) && $0.contains("VERIFIED disabled") })
  #expect(!app.commandLog.contains { $0.contains(b.udid) && $0.contains("FAILED disable") })
  await app.restoreSavedState(for: a)
  #expect(await fake.disabled[a.udid] == [labels[0]])
  #expect(await fake.disabled[b.udid] == desired)
  #expect(await fake.states[a.udid] == "Booted")
  #expect(
    await eventually {
      app.commandLog.contains { $0.contains(a.udid) && $0.contains("RESTORED and verified saved") }
    })
  #expect(app.commandLog.contains { $0.contains("TIMING service-commands-only") })
  #expect(app.commandLog.contains { $0.contains("TIMING profile-total") })
}

@Test @MainActor func stopBatchCancelsActiveAndQueuedWorkButLeavesOtherBatchesRunning() async throws
{
  let selected = [device(1), device(2), device(3)]
  let other = device(4)
  let fake = ParallelSimulator(selected + [other])
  let gate = Gate()
  let unrelated = Gate()
  await fake.holdShutdown(gate)
  await fake.holdRename(other.udid, gate: unrelated)
  defer {
    Task {
      await gate.release()
      await unrelated.release()
    }
  }
  let app = model(fake)
  await app.load()
  let deletion = Task { await app.deleteSimulators(selected) }
  #expect(await eventually { await fake.commands.filter { $0.contains("shutdown") }.count == 2 })
  #expect(app.operations.queuedCount == 1)
  let id = try #require(app.batch(for: selected[0])?.id)
  let rename = Task { await app.renameSimulator(other, to: "Independent") }
  #expect(await eventually { app.batches.count == 2 })
  app.stopBatch(id)
  app.stopBatch(id)
  #expect(app.batch(for: selected[0])?.stopping == true)
  #expect(app.batch(for: other)?.stopping == false)
  await gate.release()
  await deletion.value
  #expect(app.isOperating(other))
  #expect(app.operations.entries.count == 1)
  #expect(await fake.commands.filter { $0.contains("shutdown") }.count == 2)
  #expect(await fake.commands.allSatisfy { !$0.contains("delete") })
  await unrelated.release()
  await rename.value
  #expect(app.operations.entries.isEmpty && app.batches.isEmpty)
}
