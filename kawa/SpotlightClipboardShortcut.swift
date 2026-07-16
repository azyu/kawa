import Carbon
import Cocoa

final class SpotlightClipboardShortcut {
  static let shared = SpotlightClipboardShortcut()
  static let defaultsKey = "spotlight-clipboard-shortcut"
  private static let initializedDefaultsKey =
    "spotlight-clipboard-shortcut-initialized"

  private let spotlightBundleIdentifier = "com.apple.Spotlight"
  private let symbolicHotKeysDomain = "com.apple.symbolichotkeys"
  private let symbolicHotKeysDefaultsKey = "AppleSymbolicHotKeys"
  private let spotlightSymbolicHotKeyID = "64"
  private let activationTimeout: TimeInterval = 1.5

  private let activationPollInterval: TimeInterval = 0.025
  private let filterDispatchDelay: TimeInterval = 0.05

  private var openingSequence: UInt = 0
  private var isOpening = false

  private struct SystemHotKey {
    let keyCode: UInt16
    let flags: CGEventFlags
  }

  private init() {}

  func start() {
    guard #available(macOS 26.0, *) else { return }

    registerDefaultShortcutIfNeeded()
    MASShortcutBinder.shared().bindShortcut(
      withDefaultsKey: Self.defaultsKey,
      toAction: openClipboardHistory
    )
  }

  private func registerDefaultShortcutIfNeeded() {
    let defaults = UserDefaults.standard
    guard defaults.object(forKey: Self.initializedDefaultsKey) == nil else {
      return
    }

    let shortcut = MASShortcut(
      keyCode: kVK_ANSI_V,
      modifierFlags: [.control, .command]
    )
    guard
      let data = try? NSKeyedArchiver.archivedData(
        withRootObject: shortcut,
        requiringSecureCoding: true
      )
    else {
      return
    }

    defaults.set(data, forKey: Self.defaultsKey)
    defaults.set(true, forKey: Self.initializedDefaultsKey)
  }

  private func openClipboardHistory() {
    DispatchQueue.main.async { [weak self] in
      self?.beginOpeningClipboardHistory()
    }
  }

  private func beginOpeningClipboardHistory() {
    guard !isOpening else { return }
    guard CGPreflightPostEventAccess() else {
      CGRequestPostEventAccess()
      return
    }

    isOpening = true
    openingSequence &+= 1
    let sequence = openingSequence

    if isSpotlightWindowVisible {
      showClipboardFilter(sequence: sequence)
      return
    }

    guard let spotlightHotKey = spotlightActivationHotKey else {
      finishOpening(sequence: sequence)
      showSpotlightShortcutUnavailableAlert(
        messageText: "Spotlight keyboard shortcut is disabled"
      )
      return
    }

    postShortcut(spotlightHotKey)
    waitForSpotlightWindow(
      sequence: sequence,
      deadline: ProcessInfo.processInfo.systemUptime + activationTimeout
    )
  }

  private var spotlightActivationHotKey: SystemHotKey? {
    guard
      let domain = UserDefaults.standard.persistentDomain(
        forName: symbolicHotKeysDomain
      ),
      let symbolicHotKeys =
        domain[symbolicHotKeysDefaultsKey] as? [String: Any],
      let spotlightHotKey =
        symbolicHotKeys[spotlightSymbolicHotKeyID] as? [String: Any],
      spotlightHotKey["enabled"] as? Bool == true,
      let value = spotlightHotKey["value"] as? [String: Any],
      let parameters = value["parameters"] as? [NSNumber],
      parameters.count >= 3,
      parameters[1].uint64Value <= UInt16.max
    else {
      return nil
    }

    return SystemHotKey(
      keyCode: UInt16(parameters[1].uint64Value),
      flags: CGEventFlags(rawValue: parameters[2].uint64Value)
    )
  }

  private func showSpotlightShortcutUnavailableAlert(messageText: String) {
    let alert = NSAlert()
    alert.messageText = messageText
    alert.informativeText =
      "Check the Spotlight shortcut in System Settings > Keyboard > " +
      "Keyboard Shortcuts > Spotlight."
    alert.alertStyle = .warning
    alert.addButton(withTitle: "OK")
    NSApplication.shared.activate(ignoringOtherApps: true)
    alert.runModal()
  }

  private var spotlightApplication: NSRunningApplication? {
    return NSWorkspace.shared.runningApplications.first {
      $0.bundleIdentifier == spotlightBundleIdentifier
    }
  }

  private var isSpotlightWindowVisible: Bool {
    guard let processIdentifier = spotlightApplication?.processIdentifier else {
      return false
    }
    guard
      let windows = CGWindowListCopyWindowInfo(
        [.optionOnScreenOnly, .excludeDesktopElements],
        kCGNullWindowID
      ) as? [[String: Any]]
    else {
      return false
    }

    return windows.contains { window in
      let ownerPID = window[kCGWindowOwnerPID as String] as? NSNumber
      return ownerPID?.int32Value == processIdentifier
    }
  }

  private func waitForSpotlightWindow(sequence: UInt, deadline: TimeInterval) {
    guard isOpening, sequence == openingSequence else { return }

    if isSpotlightWindowVisible {
      DispatchQueue.main.asyncAfter(deadline: .now() + filterDispatchDelay) {
        [weak self] in
        self?.showClipboardFilter(sequence: sequence)
      }
      return
    }

    guard ProcessInfo.processInfo.systemUptime < deadline else {
      finishOpening(sequence: sequence)
      showSpotlightShortcutUnavailableAlert(
        messageText: "Spotlight could not be opened"
      )
      return
    }

    DispatchQueue.main.asyncAfter(deadline: .now() + activationPollInterval) {
      [weak self] in
      self?.waitForSpotlightWindow(sequence: sequence, deadline: deadline)
    }
  }

  private func showClipboardFilter(sequence: UInt) {
    guard isOpening, sequence == openingSequence else { return }
    postShortcut(
      SystemHotKey(
        keyCode: UInt16(kVK_ANSI_4),
        flags: .maskCommand
      )
    )
    finishOpening(sequence: sequence)
  }

  private func finishOpening(sequence: UInt) {
    guard sequence == openingSequence else { return }
    isOpening = false
  }

  private func postShortcut(_ hotKey: SystemHotKey) {
    guard let source = CGEventSource(stateID: .combinedSessionState) else { return }
    guard
      let keyDown = CGEvent(
        keyboardEventSource: source,
        virtualKey: hotKey.keyCode,
        keyDown: true
      ),
      let keyUp = CGEvent(
        keyboardEventSource: source,
        virtualKey: hotKey.keyCode,
        keyDown: false
      )
    else {
      return
    }

    keyDown.flags = hotKey.flags
    keyUp.flags = hotKey.flags
    keyDown.post(tap: .cghidEventTap)
    keyUp.post(tap: .cghidEventTap)
  }
}
