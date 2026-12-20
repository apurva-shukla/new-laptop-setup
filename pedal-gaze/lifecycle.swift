import AVFoundation
import Cocoa

extension UI {
  func watch() {
    let menu = NSMenu()
    menu.addItem(withTitle: "Calibrate", action: #selector(calibrate), keyEquivalent: "").target =
      self
    menu.addItem(withTitle: "Pause tracking", action: #selector(togglePause(_:)), keyEquivalent: "")
      .target = self
    item.button?.image = NSImage(systemSymbolName: "eye", accessibilityDescription: "Pedal Gaze")
    item.menu = menu
    let workspace = NSWorkspace.shared.notificationCenter
    for name in [NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.willSleepNotification]
    {
      workspace.addObserver(forName: name, object: nil, queue: .main) { _ in
        self.sleeping = true
        self.refresh()
      }
    }
    for name in [NSWorkspace.sessionDidBecomeActiveNotification, NSWorkspace.didWakeNotification] {
      workspace.addObserver(forName: name, object: nil, queue: .main) { _ in
        self.sleeping = false
        self.refresh()
      }
    }
    Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in self.refresh() }
    refresh()
  }

  @objc func togglePause(_ sender: NSMenuItem) {
    paused.toggle()
    sender.title = paused ? "Resume tracking" : "Pause tracking"
    refresh()
  }

  func refresh() {
    let connected = pluggedIn()
    let displays = NSScreen.screens.map(\.frame)
    let desk =
      displays.contains(CGRect(x: 0, y: 0, width: 2560, height: 1440))
      && displays.contains(CGRect(x: -2560, y: 0, width: 2560, height: 1440))
    guard connected && !paused && !sleeping && desk else {
      if cam != nil {
        cam?.stop()
        cam = nil
        resetPreview()
        NSLog("Camera released")
      }
      item.button?.toolTip = paused ? "Paused" : "Waiting for FootSwitch and desk displays"
      return
    }
    if let camera = cam, camera.disconnected {
      camera.stop()
      cam = nil
      resetPreview()
    }
    if cam == nil {
      switch AVCaptureDevice.authorizationStatus(for: .video) {
      case .notDetermined:
        if !requestedCamera {
          requestedCamera = true
          AVCaptureDevice.requestAccess(for: .video) { _ in }
        }
        return
      case .authorized: break
      default:
        item.button?.toolTip = "Allow camera access for Pedal Gaze"
        return
      }
      let camera = Cam()
      guard camera.begin() else {
        item.button?.toolTip = "Waiting for Insta360 Link 2C"
        return
      }
      cam = camera
      item.button?.toolTip = "Pedal Gaze • tracking"
      NSLog("Camera started")
      if !AXIsProcessTrusted() && !requestedAX {
        requestedAX = true
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
      }
    }
    if idx >= 0 && idx < order.count { return }
    if let saved = profile, let resolved = saved.resolve(targets()) {
      if idx < 0 {
        model = saved.model
        order = []
        idx = 0
        controls.orderOut(nil)
        NSLog("Restored %ld calibrated regions", resolved.count)
      }
      points = resolved
    } else {
      if idx >= 0 { resetPreview() }
      show(controls, CGRect(x: 350, y: 42, width: 560, height: 62))
    }
  }

  func resetPreview() {
    controls.orderOut(nil)
    box.orderOut(nil)
    lastValid = 0
    current = -1
    idx = -1
    points = []
    samples = []
    rows = []
    order = []
  }
}
