// Settings window adapted from SwiftNativeBrightness, MIT, Copyright © MonitorControl contributors.
import AppKit
import Combine
import SwiftUI

@MainActor
final class SettingsWindowController: NSWindowController {
  static let minimumSize = NSSize(width: 860, height: 560)
  static let defaultSize = NSSize(width: 960, height: 680)
  let split: SettingsSplitViewController

  init(
    model: AppModel, defaults: UserDefaults = .standard,
    autosaveName: String = "SwiftSimSlim.SettingsWindow"
  ) {
    split = SettingsSplitViewController(model: model, defaults: defaults)
    let window = NSWindow(
      contentRect: NSRect(origin: .zero, size: Self.defaultSize),
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
      backing: .buffered, defer: false)
    super.init(window: window)
    window.isReleasedWhenClosed = false
    window.title = "Settings"
    window.titleVisibility = .hidden
    window.toolbarStyle = .unified
    window.contentViewController = split
    window.toolbar = split.makeToolbar()
    window.contentMinSize = Self.minimumSize
    window.setContentSize(Self.defaultSize)
    window.center()
    window.setFrameUsingName(autosaveName)
    validateSize(window)
    split.splitView.setPosition(190, ofDividerAt: 0)
    window.setFrameAutosaveName(autosaveName)
  }

  required init?(coder: NSCoder) { nil }

  func show(_ page: SettingsPage? = nil) {
    guard let window else { return }
    if let page { split.select(page) }
    validateSize(window)
    if window.isMiniaturized { window.deminiaturize(nil) }
    showWindow(nil)
    window.makeKeyAndOrderFront(nil)
  }

  private func validateSize(_ window: NSWindow) {
    let size = window.contentRect(forFrameRect: window.frame).size
    let minimum = Self.minimumSize
    if size.width < minimum.width || size.height < minimum.height {
      window.setContentSize(
        NSSize(width: max(size.width, minimum.width), height: max(size.height, minimum.height)))
    }
  }
}

@MainActor
private final class SettingsNavigation: ObservableObject {
  @Published var page = SettingsPage.general
}

extension SettingsPage {
  fileprivate var tint: Color {
    switch self {
    case .general: .gray
    case .memory: .blue
    case .disk: .orange
    case .compatibility: .green
    case .automation: .indigo
    case .appearance: .purple
    case .about: .blue
    }
  }
}

private struct SettingsSidebar: View {
  @ObservedObject var navigation: SettingsNavigation
  @State private var selection: SettingsPage?

  var body: some View {
    List(SettingsPage.allCases, selection: $selection) { page in
      Button {
        selection = page
      } label: {
        HStack(spacing: 8) {
          Image(systemName: page.symbol)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: 22, height: 22)
            .background(page.tint.gradient, in: RoundedRectangle(cornerRadius: 6))
          Text(page.rawValue)
          Spacer(minLength: 0)
        }
        .padding(.leading, 4)
        .padding(.vertical, 3)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .listRowSeparator(.hidden)
      .tag(page)
      .accessibilityIdentifier("settings-" + page.rawValue)
    }
    .listStyle(.inset)
    .scrollContentBackground(.hidden)
    .onChange(of: navigation.page, initial: true) { selection = navigation.page }
    .onChange(of: selection) {
      // Replace the detail pane only once the list has finished updating.
      if let selection, selection != navigation.page {
        navigation.page = selection
      } else if selection == nil {
        selection = navigation.page
      }
    }
  }
}

final class SettingsSplitViewController: NSSplitViewController, NSToolbarDelegate {
  private let model: AppModel
  private let defaults: UserDefaults
  private let navigation = SettingsNavigation()
  private let detail = SettingsPaneController()
  private var observation: AnyCancellable?
  private let separatorID = NSToolbarItem.Identifier("SettingsDivider")
  private let titleID = NSToolbarItem.Identifier("SettingsTitle")
  private let heading = NSTextField(labelWithString: "")

  init(model: AppModel, defaults: UserDefaults) {
    self.model = model
    self.defaults = defaults
    super.init(nibName: nil, bundle: nil)
  }

  required init?(coder: NSCoder) { nil }

  override func viewDidLoad() {
    super.viewDidLoad()
    splitView.isVertical = true
    splitView.dividerStyle = .thin
    let sidebar = SettingsPaneController()
    sidebar.display(SettingsSidebar(navigation: navigation))
    let source = NSSplitViewItem(sidebarWithViewController: sidebar)
    source.minimumThickness = 180
    source.maximumThickness = 220
    source.holdingPriority = .defaultHigh
    source.canCollapse = false
    source.canCollapseFromWindowResize = false
    source.allowsFullHeightLayout = true
    let content = NSSplitViewItem(viewController: detail)
    content.minimumThickness = 630
    addSplitViewItem(source)
    addSplitViewItem(content)
    observation = navigation.$page.removeDuplicates().sink { [weak self] page in
      self?.showPage(page)
    }
  }

  func select(_ page: SettingsPage) { navigation.page = page }

  private func showPage(_ page: SettingsPage) {
    heading.stringValue = page.rawValue
    detail.display(
      SettingsPageView(page: page) { [weak self] in self?.select($0) }
        .environment(model)
        .defaultAppStorage(defaults))
  }

  func makeToolbar() -> NSToolbar {
    _ = view
    let toolbar = NSToolbar(identifier: "SwiftSimSlimSettings")
    toolbar.delegate = self
    toolbar.displayMode = .iconOnly
    toolbar.allowsUserCustomization = false
    return toolbar
  }

  func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    [separatorID, .space, titleID, .flexibleSpace]
  }

  func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    toolbarDefaultItemIdentifiers(toolbar)
  }

  func toolbar(
    _ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
    willBeInsertedIntoToolbar flag: Bool
  ) -> NSToolbarItem? {
    if id == separatorID {
      return NSTrackingSeparatorToolbarItem(identifier: id, splitView: splitView, dividerIndex: 0)
    }
    guard id == titleID else { return nil }
    heading.font = .systemFont(ofSize: 15, weight: .semibold)
    let item = NSToolbarItem(itemIdentifier: id)
    item.view = heading
    return item
  }
}

/// AppKit owns the visible area. A long form cannot resize its host or displace the other pane.
private final class SettingsPaneController: NSViewController {
  private let viewport = NSView()

  override func loadView() {
    view = NSView()
    viewport.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(viewport)
    let safe = view.safeAreaLayoutGuide
    NSLayoutConstraint.activate([
      viewport.topAnchor.constraint(equalTo: safe.topAnchor),
      viewport.bottomAnchor.constraint(equalTo: safe.bottomAnchor),
      viewport.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
      viewport.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
    ])
  }

  override func preferredContentSizeDidChange(for controller: NSViewController) {}

  func display<Page: View>(_ page: Page) {
    _ = view
    for old in children {
      old.view.removeFromSuperview()
      old.removeFromParent()
    }
    let host = NSHostingController(rootView: page)
    host.sizingOptions = []
    addChild(host)
    host.view.translatesAutoresizingMaskIntoConstraints = true
    host.view.autoresizingMask = [.width, .height]
    host.view.frame = viewport.bounds
    viewport.addSubview(host.view)
  }
}
