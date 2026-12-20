import Cocoa

// Only the device-scoped A trigger requests focus. A second A stops in place.
func recording() -> Bool {
  guard
    let ray = NSRunningApplication.runningApplications(withBundleIdentifier: "com.raycast.macos")
      .first
  else { return false }
  let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, 0) as? [[String: Any]] ?? []
  return windows.contains { item in
    guard item["kCGWindowOwnerPID"] as? pid_t == ray.processIdentifier,
      item["kCGWindowLayer"] as? Int == 101,
      let b = item["kCGWindowBounds"] as? [String: Any]
    else { return false }
    return b["Width"] as? Int == 120 && b["Height"] as? Int == 36
  }
}
func hyperReturn() {
  for down in [true, false] {
    let event = CGEvent(keyboardEventSource: nil, virtualKey: 36, keyDown: down)
    event?.flags = [.maskCommand, .maskShift, .maskAlternate, .maskControl]
    event?.post(tap: .cghidEventTap)
  }
}
let pedal = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
struct Aim {
  let window: Target
  var region: CGRect { window.frame }
  var name: String { window.name == "ChatGPT" ? "Codex" : window.name }
}
