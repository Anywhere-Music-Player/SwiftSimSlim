import CoreGraphics
import Observation

@Observable @MainActor
final class ScreenPreviews {
  typealias Capture = @MainActor (SimulatorScreen) async throws -> CGImage

  private(set) var images: [SimulatorScreen: CGImage] = [:]
  private(set) var unavailable: Set<SimulatorScreen> = []
  @ObservationIgnored private var visible: Set<SimulatorScreen> = []
  @ObservationIgnored private var queue: [SimulatorScreen] = []
  @ObservationIgnored private var running: [SimulatorScreen: Task<Void, Never>] = [:]

  func show(_ screens: Set<SimulatorScreen>, capture: @escaping Capture) {
    let added = screens.subtracting(visible)
    visible = screens
    images = images.filter { screens.contains($0.key) }
    unavailable.formIntersection(screens)
    queue.removeAll { !screens.contains($0) }
    for (screen, task) in running where !screens.contains(screen) { task.cancel() }
    enqueue(added, capture: capture)
  }

  func refresh(capture: @escaping Capture) {
    enqueue(visible, capture: capture)
  }

  private func enqueue(_ screens: Set<SimulatorScreen>, capture: @escaping Capture) {
    for screen in screens.sorted() where running[screen] == nil && !queue.contains(screen) {
      queue.append(screen)
    }
    startQueued(capture)
  }

  private func startQueued(_ capture: @escaping Capture) {
    while running.count < 4, !queue.isEmpty {
      let screen = queue.removeFirst()
      running[screen] = Task {
        let image = Task.isCancelled ? nil : try? await capture(screen)
        running[screen] = nil
        if visible.contains(screen) {
          if Task.isCancelled {
            queue.append(screen)
          } else {
            images[screen] = image
            if image == nil { unavailable.insert(screen) } else { unavailable.remove(screen) }
          }
        }
        startQueued(capture)
      }
    }
  }
}
