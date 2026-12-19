import AppKit
import Testing

@testable import SwiftSimSlim

@MainActor
private func descendants<T: NSView>(_ root: NSView, of type: T.Type) -> [T] {
  root.subviews.flatMap { child in
    ([child as? T].compactMap { $0 }) + descendants(child, of: type)
  }
}

@Test @MainActor func settingsWindowKeepsNavigationVisible() async throws {
  let suite = "SwiftSimSlim-settings-layout-" + UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer {
    NSWindow.removeFrame(usingName: suite)
    defaults.removePersistentDomain(forName: suite)
  }
  let model = AppModel(deviceSets: [], defaults: defaults)
  let stale = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 180, height: 100), styleMask: [.titled],
    backing: .buffered, defer: false)
  stale.center()
  stale.saveFrame(usingName: suite)
  let controller = SettingsWindowController(model: model, defaults: defaults, autosaveName: suite)
  let window = try #require(controller.window)
  defer { controller.close() }
  let split = controller.split
  let root = try #require(window.contentView)
  let sidebar = split.splitViewItems[0]
  let detail = split.splitViewItems[1]
  let left = try #require(sidebar.viewController.children.first?.view)
  let title = try #require(window.toolbar?.items.compactMap { $0.view as? NSTextField }.first)
  func settle() async throws {
    try await Task.sleep(for: .milliseconds(140))
    root.layoutSubtreeIfNeeded()
  }
  func check(_ page: SettingsPage, frame: NSRect) throws {
    #expect(window.frame == frame)
    #expect(!sidebar.isCollapsed && !sidebar.canCollapse && !sidebar.canCollapseFromWindowResize)
    #expect(left.bounds.width >= 179)
    #expect(title.stringValue == page.rawValue)
    #expect(detail.viewController.children.count == 1)
    let right = try #require(detail.viewController.children.first?.view)
    for pane in [left, right] {
      let rect = pane.convert(pane.bounds, to: nil)
      #expect(rect.maxY <= window.contentLayoutRect.maxY + 1)
      #expect(rect.minY >= window.contentLayoutRect.minY - 1)
      #expect(rect.height > 400)
    }
  }
  let output = ProcessInfo.processInfo.environment["SWIFTSIMSLIM_SETTINGS_DIR"]
  func selectRow(_ index: Int, in list: NSTableView) throws {
    let row = list.rect(ofRow: index)
    let location = list.convert(NSPoint(x: row.midX, y: row.midY), to: nil)
    let target = try #require(root.hitTest(location))
    try #require(target === list || target.isDescendant(of: list))
    // Keep ordinary unit tests independent of mouse event tracking in the test host.
    guard output != nil else {
      list.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
      return
    }

    func event(_ type: NSEvent.EventType) throws -> NSEvent {
      try #require(
        NSEvent.mouseEvent(
          with: type, location: location, modifierFlags: [],
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
          context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0))
    }
    let down = try event(.leftMouseDown)
    // Deliver both halves of the click through the same test application event queue.
    NSApp.postEvent(try event(.leftMouseUp), atStart: true)
    NSApp.postEvent(down, atStart: true)
  }
  func render(_ name: String) throws {
    guard let path = output else { return }
    let root = try #require(root.superview)
    let bitmap = try #require(root.bitmapImageRepForCachingDisplay(in: root.bounds))
    root.cacheDisplay(in: root.bounds, to: bitmap)
    let context = try #require(NSGraphicsContext(bitmapImageRep: bitmap))
    context.cgContext.setBlendMode(.destinationOver)
    context.cgContext.setFillColor(NSColor.white.cgColor)
    context.cgContext.fill(CGRect(x: 0, y: 0, width: bitmap.pixelsWide, height: bitmap.pixelsHigh))
    let png = try #require(bitmap.representation(using: .png, properties: [:]))
    try png.write(to: URL(fileURLWithPath: path).appendingPathComponent(name + ".png"))
  }
  window.appearance = NSAppearance(named: .aqua)
  controller.show(.memory)
  try await settle()
  #expect(window.frame.width >= SettingsWindowController.minimumSize.width)
  #expect(window.frame.height >= SettingsWindowController.minimumSize.height)
  #expect(window.styleMask.contains(.resizable))
  #expect(window.standardWindowButton(.zoomButton)?.isEnabled == true)
  #expect(window.contentMinSize == SettingsWindowController.minimumSize)
  let list = try #require(descendants(left, of: NSTableView.self).first)
  #expect(list.numberOfRows == SettingsPage.allCases.count)
  window.setContentSize(SettingsWindowController.defaultSize)
  window.center()
  try await settle()
  try render("Default")
  for size in [SettingsWindowController.minimumSize, NSSize(width: 1060, height: 740)] {
    window.setContentSize(size)
    window.center()
    try await settle()
    let frame = window.frame
    #expect(window.contentRect(forFrameRect: frame).size == size)
    for (index, page) in SettingsPage.allCases.enumerated() {
      try selectRow(index, in: list)
      for _ in 0..<40 where title.stringValue != page.rawValue || list.selectedRow != index {
        try await Task.sleep(for: .milliseconds(40))
      }
      try await settle()
      #expect(list.selectedRow == index)
      try check(page, frame: frame)
      #expect(list.rows(in: list.visibleRect).length == SettingsPage.allCases.count)
      let name = "\(page.rawValue)-\(Int(size.width))"
      try render(name)
      try #require(title.stringValue == page.rawValue)
      if page == .memory || page == .disk || page == .compatibility {
        let right = try #require(detail.viewController.children.first?.view)
        if page == .compatibility, output != nil {
          let switches = descendants(right, of: NSSwitch.self).filter { !$0.visibleRect.isEmpty }
            .sorted { $0.convert($0.bounds, to: nil).midY > $1.convert($1.bounds, to: nil).midY }
          let services = ServiceCatalog.HighRisk.allCases
          try #require(switches.count >= services.count)
          for (service, control) in zip(services, switches) {
            #expect(control.state == .on && control.isEnabled)
            control.performClick(nil)
            try await settle()
            #expect(model.settings.disabledHighRisk == [service])
            control.performClick(nil)
            try await settle()
            #expect(model.settings.disabledHighRisk.isEmpty)
          }
          if switches.count > services.count {
            let downloads = switches[services.count]
            for keep in [true, false] {
              downloads.performClick(nil)
              try await settle()
              #expect(model.serviceIsKept(ServiceCatalog.backgroundTransfers) == keep)
              if keep { try render(name + "-on") }
            }
          }
        }
        let scrolls = descendants(right, of: NSScrollView.self)
        let scroll = try #require(scrolls.first)
        if (scroll.documentView?.frame.height ?? 0) <= scroll.contentView.bounds.height + 1 {
          #expect(page == .compatibility || (page == .disk && size.width > 860))
          continue
        }
        let document = try #require(scroll.documentView)
        let origin = scroll.contentView.bounds.origin
        scroll.contentView.scroll(
          to: NSPoint(x: 0, y: document.bounds.height - scroll.contentView.bounds.height))
        scroll.reflectScrolledClipView(scroll.contentView)
        try await settle()
        try render(name + "-end")
        #expect(scroll.contentView.bounds.origin != origin)
        try check(page, frame: frame)
        #expect(list.rows(in: list.visibleRect).length == SettingsPage.allCases.count)
      }
    }
  }
  let finalFrame = window.frame
  controller.close()
  controller.show(.compatibility)
  try await settle()
  try check(.compatibility, frame: finalFrame)
  #expect(list.selectedRow == SettingsPage.allCases.firstIndex(of: .compatibility))
  controller.close()
  window.setFrameAutosaveName("")
  let reopened = SettingsWindowController(model: model, defaults: defaults, autosaveName: suite)
  defer { reopened.close() }
  #expect(reopened.window?.frame == finalFrame)
}
