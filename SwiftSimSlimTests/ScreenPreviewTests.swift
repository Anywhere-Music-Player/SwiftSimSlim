import AppKit
import Testing

@testable import SwiftSimSlim

@MainActor
private func sampleImage() throws -> CGImage {
  let bitmap = try #require(
    CGContext(
      data: nil, width: 40, height: 80, bitsPerComponent: 8,
      bytesPerRow: 160, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
  bitmap.setFillColor(CGColor(red: 0.15, green: 0.45, blue: 0.85, alpha: 1))
  bitmap.fill(CGRect(x: 0, y: 0, width: 40, height: 80))
  return try #require(bitmap.makeImage())
}

@Test @MainActor func previewQueueLimitsConcurrencyAndStopsWhenHidden() async throws {
  let previews = ScreenPreviews()
  let screens = Set((1...8).map { _ in SimulatorScreen(udid: UUID().uuidString, deviceSet: "") })
  let image = try sampleImage()
  var pending: [SimulatorScreen: CheckedContinuation<Void, Never>] = [:]
  var total = 0
  let capture: ScreenPreviews.Capture = { screen in
    total += 1
    await withCheckedContinuation { pending[screen] = $0 }
    return image
  }
  previews.show(screens, capture: capture)
  for _ in 0..<200 where pending.count < 4 { try await Task.sleep(for: .milliseconds(5)) }
  #expect(total == 4)
  previews.refresh(capture: capture)
  let first = try #require(pending.keys.first)
  pending.removeValue(forKey: first)?.resume()
  // The next capture starts in a new task after the first image is published.
  for _ in 0..<200 where previews.images[first] == nil || total < 5 {
    try await Task.sleep(for: .milliseconds(5))
  }
  #expect(previews.images[first] != nil)
  #expect(total == 5)
  previews.show([], capture: capture)
  for continuation in pending.values { continuation.resume() }
  pending.removeAll()
  previews.refresh(capture: capture)
  try await Task.sleep(for: .milliseconds(25))
  #expect(previews.images.isEmpty && total == 5)
  previews.show([first], capture: { _ in image })
  for _ in 0..<200 where previews.images[first] == nil {
    try await Task.sleep(for: .milliseconds(5))
  }
  #expect(previews.images[first] != nil)
}

@Test @MainActor func screenshotUsesExactSetAndRetriesOnlyThePrimaryDisplay() async throws {
  let set = "/fixture"
  let screen = SimulatorScreen(udid: UUID().uuidString, deviceSet: set)
  let jpeg = try #require(
    NSBitmapImageRep(cgImage: try sampleImage()).representation(using: .jpeg, properties: [:]))
  actor Captures {
    var commands: [[String]] = []
    func run(_ args: [String], jpeg: Data) throws -> CommandResult {
      commands.append(args)
      if args.contains("--display=2") {
        try jpeg.write(to: URL(fileURLWithPath: try #require(args.last)))
        return CommandResult(data: Data(), errorData: Data(), status: 0)
      }
      return CommandResult(
        data: Data(),
        errorData: Data("--display=1 LCD (primary-1)\n--display=2 LCD (primary)".utf8), status: 1)
    }
  }
  let calls = Captures()
  let backend = SwiftSimSlimBackend(
    runner: CommandRunner(executor: { _, args in try await calls.run(args, jpeg: jpeg) }),
    deviceSets: [set])
  let thumbnail = try await backend.screenThumbnail(screen)
  #expect(thumbnail.height > thumbnail.width)
  let args = ["simctl", "--set", set, "io", screen.udid, "screenshot", "--type=jpeg"]
  let commands = await calls.commands
  let file = try #require(commands.first?.last)
  #expect(commands == [args + [file], args + ["--display=2", file]])
  #expect(!FileManager.default.fileExists(atPath: file))
  await #expect(throws: SimulatorError.self) {
    try await backend.screenThumbnail(.init(udid: "all", deviceSet: set))
  }
  await #expect(throws: SimulatorError.self) {
    try await backend.screenThumbnail(.init(udid: screen.udid, deviceSet: "other"))
  }
  #expect(await calls.commands.count == 2)
}

#if DEBUG
  import SwiftUI

  @Test @MainActor func tableAndGridSwitchCaptureWithVisibleRowsAtMinimumWindowWidth() async throws
  {
    let suite = "SwiftSimSlim-screen-tests-" + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let devices = (1...7).map { index in
      [
        "udid": String(format: "00000000-0000-0000-0000-%012d", index),
        "name": "iPhone Pro \(index)", "state": index < 3 ? "Booted" : "Shutdown",
      ]
    }
    let listed = try JSONSerialization.data(withJSONObject: ["devices": ["iOS-27-2": devices]])
    let jpeg = try #require(
      NSBitmapImageRep(cgImage: try sampleImage()).representation(using: .jpeg, properties: [:]))
    actor Captured {
      var ids: [String] = []
      func add(_ id: String) { ids.append(id) }
    }
    let captured = Captured()
    let runner = CommandRunner(executor: { _, args in
      if args.contains("list") { return .init(data: listed, errorData: Data(), status: 0) }
      if let index = args.firstIndex(of: "io") {
        await captured.add(args[index + 1])
        try jpeg.write(to: URL(fileURLWithPath: try #require(args.last)))
        return .init(data: Data(), errorData: Data(), status: 0)
      }
      let output =
        args.contains("print-disabled") ? "disabled services = (no disabled services)" : ""
      return .init(data: Data(output.utf8), errorData: Data(), status: 0)
    })
    let model = AppModel(
      deviceSets: ["/fixture"], runner: runner, defaults: defaults, automaticallyMeasureDisk: false)
    await model.load()
    #expect(model.devices.count == 7)
    model.settings.previewSeconds = 2
    let size = CGSize(width: 1080, height: 700)
    let host = NSHostingView(
      rootView: ContentView().environment(model).defaultAppStorage(defaults)
        .environment(\.scenePhase, .active).frame(width: size.width, height: size.height))
    let window = NSWindow(
      contentRect: CGRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered,
      defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = host
    window.orderBack(nil)
    defer {
      window.orderOut(nil)
      window.close()
    }
    // Send events only to this test window. Coordinates are points in the
    // fixed 1080 x 700 reference layout, measured from the top right.
    func clickControl(trailing: CGFloat) throws {
      let point = CGPoint(
        x: host.bounds.maxX - trailing,
        y: host.isFlipped ? 104 : host.bounds.maxY - 104)
      let location = host.convert(point, to: nil)
      func event(_ type: NSEvent.EventType) throws -> NSEvent {
        guard
          let event = NSEvent.mouseEvent(
            with: type, location: location, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0)
        else { throw SimulatorError("Could not create test-window click.") }
        return event
      }
      let up = try event(.leftMouseUp)
      NSApp.postEvent(up, atStart: true)
      window.sendEvent(try event(.leftMouseDown))
    }
    func snapshot(_ name: String) throws {
      guard let path = ProcessInfo.processInfo.environment["SWIFTSIMSLIM_SCREEN_REPORT"] else {
        return
      }
      host.layoutSubtreeIfNeeded()
      let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
      host.cacheDisplay(in: host.bounds, to: bitmap)
      try #require(bitmap.representation(using: .png, properties: [:])).write(
        to: URL(fileURLWithPath: path).appendingPathComponent(name + ".png"))
    }
    func waitForCaptures(after start: Int) async throws {
      for _ in 0..<150 where await captured.ids.count < start + 2 {
        try await Task.sleep(for: .milliseconds(20))
      }
      #expect(await captured.ids.count >= start + 2)
      try await Task.sleep(for: .milliseconds(150))
    }
    try await Task.sleep(for: .milliseconds(400))
    #expect(await captured.ids.isEmpty)
    try snapshot("table")
    // All three controls keep identical hit targets across layouts.
    let checkbox: CGFloat = 222
    let small: CGFloat = 134
    let large: CGFloat = 106
    let table: CGFloat = 61
    let grid: CGFloat = 35
    func select(_ x: CGFloat, key: String, value: String) async throws {
      try clickControl(trailing: x)
      try await Task.sleep(for: .milliseconds(250))
      #expect(defaults.string(forKey: key) == value)
    }
    func expectStopped(after stopped: Int) async throws {
      try await Task.sleep(for: .milliseconds(150))
      try await Task.sleep(for: .milliseconds(2200))
      #expect(await captured.ids.count == stopped)
      #expect(!defaults.bool(forKey: "tableScreenPreviews"))
    }
    try clickControl(trailing: checkbox)
    try await waitForCaptures(after: 0)
    try snapshot("table-previews")
    try await select(large, key: "gridPreviewSize", value: "2×")
    try snapshot("table-large")
    try await select(grid, key: "simulatorLayout", value: "Grid")
    #expect(defaults.string(forKey: "gridPreviewSize") == "2×")
    try snapshot("grid-large")
    let previous = await captured.ids.count
    try await select(small, key: "gridPreviewSize", value: "1×")
    try await waitForCaptures(after: previous)
    try snapshot("grid")
    let refreshing = await captured.ids.count
    try await Task.sleep(for: .milliseconds(2200))
    #expect(await captured.ids.count > refreshing)
    try clickControl(trailing: checkbox)
    try await expectStopped(after: captured.ids.count)
    try snapshot("grid-hidden")
    let hidden = await captured.ids.count
    try await select(table, key: "simulatorLayout", value: "Table")
    #expect(await captured.ids.count == hidden)
    try clickControl(trailing: checkbox)
    try await waitForCaptures(after: hidden)
    try await select(large, key: "gridPreviewSize", value: "2×")
    try await select(small, key: "gridPreviewSize", value: "1×")
    try clickControl(trailing: checkbox)
    try await expectStopped(after: captured.ids.count)
    let final = await captured.ids
    #expect(Set(final) == Set(devices.prefix(2).compactMap { $0["udid"] }))
  }
#endif
