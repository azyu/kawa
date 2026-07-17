import ApplicationServices
import Cocoa
import CoreGraphics

enum KawaPermission: CaseIterable {
  case inputMonitoring
  case accessibility

  var title: String {
    switch self {
    case .inputMonitoring:
      return "Input Monitoring"
    case .accessibility:
      return "Accessibility"
    }
  }

  fileprivate var settingsAnchor: String {
    switch self {
    case .inputMonitoring:
      return "Privacy_ListenEvent"
    case .accessibility:
      return "Privacy_Accessibility"
    }
  }
}

enum PermissionManager {
  static var hasMissingRequiredPermission: Bool {
    return KawaPermission.allCases.contains { !isGranted($0) }
  }

  static func isGranted(_ permission: KawaPermission) -> Bool {
    switch permission {
    case .inputMonitoring:
      return CGPreflightListenEventAccess()
    case .accessibility:
      return AXIsProcessTrusted()
    }
  }

  @discardableResult
  static func request(_ permission: KawaPermission) -> Bool {
    switch permission {
    case .inputMonitoring:
      return CGRequestListenEventAccess()
    case .accessibility:
      let options = [
        kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true
      ] as CFDictionary
      return AXIsProcessTrustedWithOptions(options)
    }
  }

  @discardableResult
  static func openSystemSettings(for permission: KawaPermission) -> Bool {
    guard let url = URL(
      string: "x-apple.systempreferences:com.apple.preference.security?\(permission.settingsAnchor)"
    ) else {
      return false
    }
    return NSWorkspace.shared.open(url)
  }
}
