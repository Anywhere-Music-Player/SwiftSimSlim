import Foundation
import ImageIO

struct SimulatorScreen: Hashable, Comparable, Sendable {
  let udid: String
  let deviceSet: String
  var large = false

  static func < (lhs: Self, rhs: Self) -> Bool {
    if lhs.deviceSet != rhs.deviceSet { return lhs.deviceSet < rhs.deviceSet }
    if lhs.udid != rhs.udid { return lhs.udid < rhs.udid }
    return !lhs.large && rhs.large
  }
}

extension SwiftSimSlimBackend {
  func screenThumbnail(_ screen: SimulatorScreen) async throws -> CGImage {
    guard UUID(uuidString: screen.udid) != nil, deviceSets.contains(screen.deviceSet) else {
      throw SimulatorError("Invalid simulator screen.")
    }
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
      "SwiftSimSlim-preview-" + UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(
      at: directory, withIntermediateDirectories: false,
      attributes: [.posixPermissions: 0o700])
    defer { try? FileManager.default.removeItem(at: directory) }
    // Some simctl versions treat "-" as a filename, even when help advertises stdout.
    let frame = directory.appendingPathComponent("screen.jpg")
    let args =
      ["simctl"] + (screen.deviceSet.isEmpty ? [] : ["--set", screen.deviceSet])
      + ["io", screen.udid, "screenshot", "--type=jpeg"]
    func capture(display: [String]) async throws -> CommandResult {
      try Task.checkCancellation()
      return try await runner.run(
        "/usr/bin/xcrun", args + display + [frame.path], timeout: 8, log: false)
    }
    var result = try await capture(display: [])
    if result.status != 0 {
      let lines = (result.diagnostic + "\n" + result.text).split(separator: "\n")
      if let primary = lines.first(where: { $0.contains("(primary)") }),
        let flag = primary.split(whereSeparator: \.isWhitespace).first(where: {
          $0.hasPrefix("--display=")
        }),
        let id = UInt(flag.dropFirst("--display=".count))
      {
        result = try await capture(display: ["--display=\(id)"])
      }
    }
    _ = try result.checked()
    try Task.checkCancellation()
    guard let source = CGImageSourceCreateWithURL(frame as CFURL, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(
        source, 0,
        [
          kCGImageSourceCreateThumbnailFromImageAlways: true,
          kCGImageSourceCreateThumbnailWithTransform: true,
          kCGImageSourceShouldCacheImmediately: true,
          kCGImageSourceThumbnailMaxPixelSize: screen.large ? 736 : 540,
        ] as CFDictionary)
    else { throw SimulatorError("Could not read the simulator screen.") }
    return image
  }
}
