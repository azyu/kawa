import Cocoa

@NSApplicationMain
class AppDelegate: NSObject, NSApplicationDelegate {
  let statusBar = StatusBar.shared

  var justLaunched: Bool = true

  func applicationDidFinishLaunching(_ aNotification: Notification) {
    reconcilePermissionDependentFeatures()
    SpotlightClipboardShortcut.shared.start()

    if PermissionManager.hasMissingRequiredPermission {
      DispatchQueue.main.async {
        PermissionWindowController.shared.showAndActivate()
      }
    }

    if PermanentStorage.launchedForTheFirstTime {
      PermanentStorage.launchedForTheFirstTime = false
    }
  }

  func applicationDidBecomeActive(_ notification: Notification) {
    PermissionWindowController.refreshVisibleWindow()
    reconcilePermissionDependentFeatures()

    if !PermissionWindowController.isVisible &&
      (!justLaunched || PermanentStorage.launchedForTheFirstTime) {
      showPreferences()
    }

    if justLaunched {
      justLaunched = false
    }
  }

  @IBAction func showPreferences(_ sender: AnyObject? = nil) {
    MainWindowController.shared.showAndActivate(self)
  }

  @IBAction func hidePreferences(_ sender: AnyObject?) {
    MainWindowController.shared.close()
  }

  private func reconcilePermissionDependentFeatures() {
    let monitorEnabled =
      PermanentStorage.modifierToggleEnabled ||
      PermanentStorage.shiftSpaceToggleEnabled
    guard
      monitorEnabled,
      PermissionManager.isGranted(.inputMonitoring)
    else {
      ModifierToggleMonitor.shared.stop()
      return
    }

    ModifierToggleMonitor.shared.start()
    ModifierToggleMonitor.shared.ensureShiftSpaceState()
  }
}
