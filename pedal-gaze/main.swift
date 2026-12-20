import AVFoundation
import Cocoa
import Vision

struct Target {
  let pid: pid_t
  let frame: CGRect
  let name: String
}
func targets() -> [Target] {
  let screen = CGRect(x: -2560, y: 0, width: 5120, height: 1440)
  var result: [Target] = []
  for item in CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], 0)
    as? [[String: Any]] ?? []
  {
    guard item["kCGWindowLayer"] as? Int == 0, let pid = item["kCGWindowOwnerPID"] as? pid_t,
      pid != getpid(), let bounds = item["kCGWindowBounds"],
      let r = CGRect(dictionaryRepresentation: bounds as! CFDictionary),
      let name = item["kCGWindowOwnerName"] as? String, r.width > 350, r.height > 270,
      screen.contains(r.center),
      !result.contains(where: { $0.frame.contains(r.center) })
    else { continue }
    result.append(Target(pid: pid, frame: r, name: name))
  }
  return result.sorted { $0.frame.midX < $1.frame.midX }
}
extension CGRect { var center: CGPoint { CGPoint(x: midX, y: midY) } }
typealias Vector = [Double]
func mean(_ samples: [Vector]) -> Vector {
  samples[0].indices.map { i in samples.reduce(0.0) { $0 + $1[i] } / Double(samples.count) }
}
func feature(_ f: VNFaceObservation) -> Vector? {
  guard let l = f.landmarks, let left = l.leftEye, let right = l.rightEye, let lp = l.leftPupil,
    let rp = l.rightPupil,
    let nose = l.nose, let a = lp.normalizedPoints.first, let b = rp.normalizedPoints.first
  else { return nil }
  func center(_ r: VNFaceLandmarkRegion2D) -> CGPoint {
    let p = r.normalizedPoints
    return CGPoint(
      x: p.map { $0.x }.reduce(0, +) / CGFloat(p.count),
      y: p.map { $0.y }.reduce(0, +) / CGFloat(p.count))
  }
  let u = center(left)
  let v = center(right)
  let n = center(nose)
  let d = max(abs(u.x - v.x), 0.05)
  let x = (a.x - u.x + b.x - v.x) / d
  let y = (a.y - u.y + b.y - v.y) / d
  return [
    f.yaw?.doubleValue ?? 0, Double((n.x - (u.x + v.x) / 2) / d), Double(x), Double(y),
    Double((n.y - (u.y + v.y) / 2) / d), Double(f.boundingBox.midX), Double(f.boundingBox.midY),
  ]
}
class Cam: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
  let session = AVCaptureSession()
  let queue = DispatchQueue(label: "gaze")
  var last = 0.0
  var device: AVCaptureDevice?
  var disconnected: Bool { device?.isConnected != true }
  func stop() { queue.async { self.session.stopRunning() } }
  func begin() -> Bool {
    guard
      let camera = AVCaptureDevice.DiscoverySession(
        deviceTypes: [.external], mediaType: .video, position: .unspecified
      ).devices.first(where: { $0.localizedName.contains("Insta360 Link 2C") }),
      let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input)
    else { return false }
    device = camera
    session.addInput(input)
    if session.canSetSessionPreset(.hd1280x720) { session.sessionPreset = .hd1280x720 }
    let output = AVCaptureVideoDataOutput()
    output.alwaysDiscardsLateVideoFrames = true
    output.setSampleBufferDelegate(self, queue: queue)
    session.addOutput(output)
    queue.async { self.session.startRunning() }
    return true
  }
  func captureOutput(
    _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
    from connection: AVCaptureConnection
  ) {
    let t = ProcessInfo.processInfo.systemUptime
    guard t - last > 0.065, let px = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
    last = t
    let req = VNDetectFaceLandmarksRequest()
    try? VNImageRequestHandler(cvPixelBuffer: px, orientation: .up, options: [:]).perform([req])
    let vec = req.results?.max(by: { $0.boundingBox.width < $1.boundingBox.width }).flatMap(feature)
    DispatchQueue.main.async { if ui.cam === self { ui.sample(vec) } }
  }
}
func makeOverlay(_ size: NSSize) -> NSPanel {
  let p = NSPanel(
    contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
    backing: .buffered, defer: false)
  p.isFloatingPanel = true
  p.level = .statusBar
  p.isOpaque = false
  p.backgroundColor = .clear
  p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
  p.contentView!.wantsLayer = true
  p.contentView!.layer!.cornerRadius = 12
  p.ignoresMouseEvents = true
  return p
}
let electricGreen = NSColor(srgbRed: 0.22, green: 1, blue: 0.08, alpha: 1)
func show(_ p: NSPanel, _ r: CGRect) {
  p.setFrame(NSRect(x: r.minX, y: 1440 - r.maxY, width: r.width, height: r.height), display: true)
  p.orderFrontRegardless()
}

class UI: NSObject {
  var cam: Cam?
  var paused = false, sleeping = false, requestedCamera = false, requestedAX = false
  var profiles = Profile.all()
  var activeFrames = [CGRect]()
  let detail = NSMenuItem(title: "Starting", action: nil, keyEquivalent: "")
  var menuState = ""
  let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

  let controls = makeOverlay(NSSize(width: 560, height: 62)), box = makeOverlay(.zero)
  let status = NSTextField(labelWithString: "Starting camera…")
  var points: [Aim] = [], samples: [Vector] = []
  var rows = [[Vector]](), model = ReadingModel(), order = [Int](), counts = [[Int]]()
  var elapsed = 0.0, lastSample = 0.0
  var idx = -1, current = -1
  var start = 0.0, lastValid = 0.0, next = 0.0
  var busy = false, lastPress = -1.0
  var now: Double { ProcessInfo.processInfo.systemUptime }
  func launch() {
    signal(SIGUSR1, SIG_IGN)
    pedal.setEventHandler { self.confirm() }
    pedal.resume()
    controls.ignoresMouseEvents = false
    controls.backgroundColor = NSColor(white: 0.08, alpha: 0.97)
    status.frame = NSRect(x: 14, y: 31, width: 535, height: 23)
    status.font = .boldSystemFont(ofSize: 14)
    status.textColor = .white
    controls.contentView!.addSubview(status)
    for (i, pair) in [
      ("Start guided reading", #selector(calibrate)), ("Pause tracking", #selector(pause)),
    ].enumerated() {
      let b = NSButton(title: pair.0, target: self, action: pair.1)
      b.frame = NSRect(x: 8 + i * 273, y: 3, width: 270, height: 28)
      controls.contentView!.addSubview(b)
    }

    box.contentView!.layer!.borderWidth = 2
    box.contentView!.layer!.borderColor = electricGreen.cgColor
    Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in self.tick() }
    watch()
  }
  @objc func pause() {
    if let menuItem = item.menu?.items.last { togglePause(menuItem) }
  }
  @objc func calibrate() {
    guard cam != nil, !busy, !recording() else { return }
    show(controls, CGRect(x: 350, y: 42, width: 560, height: 62))
    var seen = Set<pid_t>()
    let visible = targets().filter { seen.insert($0.pid).inserted }.map { Aim(window: $0) }
    guard !visible.isEmpty else { return }
    points = visible
    order = Array(points.indices)
    if points.count > 1 { order += Array(points.indices.dropFirst()) + [0] }
    rows = Array(repeating: [], count: points.count)
    counts = Array(repeating: Array(repeating: 0, count: points.count), count: points.count)
    print("Columns", points.map { $0.name })
    idx = 0
    step()
  }
  func tick() {
    if idx >= 0 && idx < order.count {
      if now - lastValid > 0.6 { status.stringValue = "Tracking paused • Keep your face visible" }
      return
    }
    if now - lastValid > 0.5 {
      box.orderOut(nil)
      current = -1
      samples = []
      if idx >= 0 { status.stringValue = "Lost face • Turn slightly toward the camera" }
    }
  }
  func sample(_ v: Vector?) {
    guard let v = v, v.allSatisfy({ $0.isFinite }) else { return }
    if lastValid == 0 { NSLog("Face detected, accessibility %d", AXIsProcessTrusted() ? 1 : 0) }
    lastValid = now
    if idx < 0 {
      status.stringValue =
        profiles.isEmpty
        ? "Ready • Start guided reading and follow the green outline"
        : "New window layout • Start guided reading to save it"
      return
    }
    if idx < order.count {
      collect(v)
      return
    }
    samples.append(v)
    if samples.count > 6 { samples.removeFirst() }
    guard samples.count >= 4 else { return }
    let a = points[classify(mean(samples))]
    show(box, a.region.insetBy(dx: 4, dy: 4))
    if now > next { status.stringValue = "\(a.name)  •  A to focus and dictate" }
  }
  func message(_ s: String) {
    status.stringValue = s
    next = now + 1.6
    print(s)
  }
  func confirm() {
    guard !busy, now - lastPress > 0.45 else { return }
    lastPress = now
    if recording() {
      message("Stopping dictation in place")
      hyperReturn()
      return
    }
    if idx >= 0 && idx < order.count { return }
    if idx < 0 {
      message("Uncalibrated • Dictating in the current field")
      hyperReturn()
      return
    }
    guard current >= 0, points.indices.contains(current), now - lastValid < 0.5 else {
      message("No target • Look at the window and tap A again")
      return
    }
    let a = points[current]
    let w = a.window
    guard targets().contains(where: { $0.pid == w.pid && $0.frame == w.frame }),
      let app = NSRunningApplication(processIdentifier: w.pid)
    else {
      message("Layout changed • Recalibrate")
      return
    }
    guard AXIsProcessTrusted() else {
      message("Accessibility unavailable")
      return
    }
    let e = AXUIElementCreateApplication(w.pid)
    guard
      let win = (read(e, "AXWindows") as? [AXUIElement])?.first(where: {
        rect($0)?.insetBy(dx: -5, dy: -5).contains(w.frame.center) == true
      })
    else {
      message("Window unavailable")
      return
    }
    busy = true
    app.activate(options: [])
    AXUIElementPerformAction(win, "AXRaise" as CFString)
    DispatchQueue.global().async {
      let candidates = fields(win).filter { w.frame.contains($0.1.center) }
      DispatchQueue.main.async {
        // Only single-composer apps get an explicit field change. In Rex or
        // multi-input windows let the app restore its own insertion point.
        if candidates.count == 1 && app.bundleIdentifier != "com.superlogical.rex" {
          self.focus(app, candidates[0].0, a, 0)
        } else {
          self.focus(app, nil, a, 0)
        }
      }
    }
  }
  func focus(_ app: NSRunningApplication, _ field: AXUIElement?, _ a: Aim, _ attempt: Int) {
    guard cam != nil, now - lastPress < 1.8, attempt < 12 else {
      busy = false
      message("Focus unconfirmed • Try A again")
      return
    }
    if app.isActive {
      if field == nil && attempt < 2 {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.045) {
          self.focus(app, nil, a, attempt + 1)
        }
        return
      }
      if field.map({ read($0, "AXFocused") as? Bool == true }) ?? true {
        busy = false
        guard !recording() else { return }
        message("\(a.name) • Dictating")
        hyperReturn()
        return
      }
      if let field = field, attempt % 2 == 0 {
        AXUIElementSetAttributeValue(field, "AXFocused" as CFString, kCFBooleanTrue)
      }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.045) {
      self.focus(app, field, a, attempt + 1)
    }
  }
}
if CommandLine.arguments.contains("--check") {
  print("FootSwitch", pluggedIn(), "profile", Profile.all().map { $0.frames.count })
  exit(0)
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let ui = UI()
ui.launch()
app.run()
