import Cocoa

final class PermissionViewController: NSViewController {
  @IBOutlet private weak var inputMonitoringStatusLabel: NSTextField!
  @IBOutlet private weak var inputMonitoringButton: NSButton!
  @IBOutlet private weak var accessibilityStatusLabel: NSTextField!
  @IBOutlet private weak var accessibilityButton: NSButton!

  override func viewWillAppear() {
    super.viewWillAppear()
    refresh()
  }

  func refresh() {
    updateRow(
      for: .inputMonitoring,
      statusLabel: inputMonitoringStatusLabel,
      button: inputMonitoringButton
    )
    updateRow(
      for: .accessibility,
      statusLabel: accessibilityStatusLabel,
      button: accessibilityButton
    )
  }

  @IBAction private func requestInputMonitoring(_ sender: NSButton) {
    request(.inputMonitoring)
  }

  @IBAction private func requestAccessibility(_ sender: NSButton) {
    request(.accessibility)
  }

  @IBAction private func closeWindow(_ sender: NSButton) {
    view.window?.close()
  }

  private func updateRow(
    for permission: KawaPermission,
    statusLabel: NSTextField,
    button: NSButton
  ) {
    let granted = PermissionManager.isGranted(permission)
    statusLabel.stringValue = granted ? "Granted" : "Not Granted"
    statusLabel.textColor = granted ? .systemGreen : .systemRed
    button.isHidden = granted
  }

  private func request(_ permission: KawaPermission) {
    PermissionManager.request(permission)
    refresh()

    guard !PermissionManager.isGranted(permission) else { return }
    guard !PermissionManager.openSystemSettings(for: permission) else { return }
    showSettingsError(for: permission)
  }

  private func showSettingsError(for permission: KawaPermission) {
    let alert = NSAlert()
    alert.alertStyle = .warning
    alert.messageText = "System Settings could not be opened"
    alert.informativeText =
      "Open System Settings > Privacy & Security > \(permission.title), then allow Kawa."
    alert.addButton(withTitle: "OK")

    if let window = view.window {
      alert.beginSheetModal(for: window)
    } else {
      alert.runModal()
    }
  }
}
