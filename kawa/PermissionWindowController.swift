import Cocoa

final class PermissionWindowController: NSWindowController {
  private static var instance: PermissionWindowController?

  static var shared: PermissionWindowController {
    if let instance = instance {
      return instance
    }
    let storyboard = NSStoryboard(name: "Main", bundle: nil)
    let controller = storyboard.instantiateController(
      withIdentifier: "PermissionWindow"
    ) as! PermissionWindowController
    instance = controller
    return controller
  }

  static func refreshVisibleWindow() {
    instance?.refreshIfVisible()
  }

  static var isVisible: Bool {
    return instance?.window?.isVisible == true
  }

  func showAndActivate(_ sender: AnyObject? = nil) {
    showWindow(sender)
    refresh()
    window?.makeKeyAndOrderFront(sender)
    NSApp.activate(ignoringOtherApps: true)
  }

  func refreshIfVisible() {
    guard isWindowLoaded, window?.isVisible == true else { return }
    refresh()
  }

  private func refresh() {
    contentViewController?.view.layoutSubtreeIfNeeded()
    (contentViewController as? PermissionViewController)?.refresh()
  }
}
