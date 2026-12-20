import AVFoundation
import Cocoa

extension UI {
  func watch() {
    let menu = NSMenu()
    menu.addItem(detail)
    menu.addItem(.separator())
    menu.addItem(
      withTitle: "Accessibility Settings…", action: #selector(accessSettings), keyEquivalent: ""
    ).target = self
    item.button?.imagePosition = .imageLeading
    item.button?.title = " Gaze"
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

  @objc func accessSettings() {
    if let url = URL(
      string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    {
      NSWorkspace.shared.open(url)
    }
  }

  func indicate(_ state: String, _ reason: String, live: Bool = false) {
    let title = "Gaze" + (state.isEmpty ? "" : " · " + state)
    guard menuState != title + reason else { return }
    menuState = title + reason
    detail.title = reason
    item.button?.toolTip = reason
    item.button?.title = " " + title
    let symbol = live ? "eye.fill" : (paused ? "pause.circle" : "eye.slash")
    let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Pedal Gaze")?
      .withSymbolConfiguration(.init(paletteColors: [live ? electricGreen : NSColor.labelColor]))
    item.button?.image = image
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
      indicate(
        paused ? "Paused" : "Idle",
        paused
          ? "Tracking paused"
          : (!connected ? "Waiting for FootSwitch" : "Waiting for desk displays"))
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
        indicate("Camera", "Allow camera access for Pedal Gaze")
        return
      }
      let camera = Cam()
      guard camera.begin() else {
        indicate("Camera", "Waiting for Insta360 Link 2C")
        return
      }
      cam = camera

      NSLog("Camera started")
      if !AXIsProcessTrusted() && !requestedAX {
        requestedAX = true
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
      }
    }
    if idx >= 0 && idx < order.count {
      indicate("Setup", "Guided reading in progress")
      return
    }
    let live = targets()
    let match = profiles.sorted { $0.frames.count > $1.frames.count }.first {
      $0.resolve(live) != nil
    }
    if let saved = match, let resolved = saved.resolve(live) {
      if idx < 0 || activeFrames != saved.frames {
        activeFrames = saved.frames
        current = -1
        samples = []
        box.orderOut(nil)
        model = saved.model
        order = []
        idx = 0
        controls.orderOut(nil)
        NSLog("Restored %ld calibrated regions", resolved.count)
      }
      points = resolved
      if !AXIsProcessTrusted() {
        indicate("Access", "Enable Pedal Gaze in Accessibility")
      } else if current < 0 || now - lastValid > 0.5 {
        indicate("Searching", "Waiting for a clear view of your face")
      } else {
        indicate("", "Tracking • " + points[current].name, live: true)
      }
    } else {
      if idx >= 0 { resetPreview() }
      indicate("Calibrate", "No saved calibration matches the visible windows")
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
