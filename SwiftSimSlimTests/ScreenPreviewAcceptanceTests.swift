import AppKit
import Testing

@testable import SwiftSimSlim

/// Read-only check on a specifically chosen, already booted device in the default set.
@Test(.enabled(if: ProcessInfo.processInfo.environment["SWIFTSIMSLIM_PREVIEW_UDID"] != nil))
func captureExistingSimulatorScreen() async throws {
  let environment = ProcessInfo.processInfo.environment
  let id = try #require(environment["SWIFTSIMSLIM_PREVIEW_UDID"])
  let backend = SwiftSimSlimBackend(deviceSets: [""])
  let device = try await backend.profileDevice(id)
  try #require(device.isBooted)
  let image = try await backend.screenThumbnail(.init(udid: device.udid, deviceSet: device.set))
  #expect(max(image.width, image.height) == 540)
  #expect(min(image.width, image.height) > 0)
  if let directory = environment["SWIFTSIMSLIM_SCREEN_REPORT"] {
    let data = try #require(
      NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
    try data.write(
      to: URL(fileURLWithPath: directory).appendingPathComponent("simulator-preview.png"))
  }
}
