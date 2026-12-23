// spacehud — a 2-second floating pill in the top-right corner that shows the
// AeroSpace workspace, layout and focused app after a shortcut.
//
// Usage: spacehud <label> [hold-seconds]
// Built into ./SpaceHUD.app/Contents/MacOS/spacehud (see build script).

import Cocoa
import Darwin

// ── single instance ──────────────────────────────────────────────────────────
// Rapid workspace switching would otherwise stack pills on top of each other.
let pidfile = "/tmp/aerospace-spacehud.pid"
if let old = try? String(contentsOfFile: pidfile, encoding: .utf8),
   let pid = pid_t(old.trimmingCharacters(in: .whitespacesAndNewlines)),
   pid > 0, pid != getpid(),
   let previous = NSRunningApplication(processIdentifier: pid),
   let executable = previous.executableURL,
   executable.resolvingSymlinksInPath() == Bundle.main.executableURL?.resolvingSymlinksInPath() {
    kill(pid, SIGTERM)
}
try? "\(ProcessInfo.processInfo.processIdentifier)\n"
    .write(toFile: pidfile, atomically: true, encoding: .utf8)

// ── args ─────────────────────────────────────────────────────────────────────
let argv = CommandLine.arguments
if argv.count < 2 { exit(0) }
let title = argv[1]
if title.isEmpty { exit(0) }
let hold: Double = argv.count > 2 ? (Double(argv[2]) ?? 1.7) : 1.7

// ── look ─────────────────────────────────────────────────────────────────────
let fontSize: CGFloat = 23
let text = NSMutableAttributedString(
    string: title,
    attributes: [
        .font: NSFont.systemFont(ofSize: fontSize, weight: .semibold),
        .foregroundColor: NSColor.white,
        .kern: 0.2,
    ]
)
// Dim the "3-" style prefix, keep the word bright, so 3-work reads quickly.
if let dash = title.firstIndex(of: "-"), dash != title.startIndex {
    let prefixLen = title.distance(from: title.startIndex, to: dash)
    text.addAttributes([
        .foregroundColor: NSColor(white: 1, alpha: 0.45),
        .font: NSFont.systemFont(ofSize: fontSize, weight: .medium),
    ], range: NSRange(location: 0, length: prefixLen))
}

let dotSize: CGFloat = 8
let padLeft: CGFloat = 20
let padRight: CGFloat = 24
let gap: CGFloat = 12
let height: CGFloat = 54

// Measure with a real NSTextField: NSString.size() under-reports for
// system-font attributed strings and the label ends up clipped.
let field = NSTextField(labelWithAttributedString: text)
field.sizeToFit()
let textWidth = ceil(field.frame.width) + 2
let textHeight = ceil(field.frame.height)
let width = padLeft + dotSize + gap + textWidth + padRight

// ── screen: follow the pointer, which AeroSpace drags to the focused monitor ─
let mouse = NSEvent.mouseLocation
let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
    ?? NSScreen.main
    ?? NSScreen.screens[0]
let vf = screen.visibleFrame
let margin: CGFloat = 22
let origin = NSPoint(x: vf.maxX - width - margin, y: vf.maxY - height - 14)

// ── app + panel ──────────────────────────────────────────────────────────────
let app = NSApplication.shared
app.setActivationPolicy(.accessory)

let panel = NSWindow(
    contentRect: NSRect(origin: origin, size: NSSize(width: width, height: height)),
    styleMask: [.borderless],
    backing: .buffered,
    defer: false
)
panel.isOpaque = false
panel.backgroundColor = .clear
panel.hasShadow = true
panel.level = .statusBar
panel.ignoresMouseEvents = true
panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
panel.isMovable = false

let root = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
root.wantsLayer = true
root.layer?.cornerRadius = 16
root.layer?.cornerCurve = .continuous
root.layer?.masksToBounds = true

let blur = NSVisualEffectView(frame: root.bounds)
blur.material = .hudWindow
blur.blendingMode = .behindWindow
blur.state = .active
blur.autoresizingMask = [.width, .height]
root.addSubview(blur)

// green accent dot, matching the JankyBorders focus color
let dot = NSView(frame: NSRect(
    x: padLeft,
    y: (height - dotSize) / 2,
    width: dotSize,
    height: dotSize
))
dot.wantsLayer = true
dot.layer?.backgroundColor = NSColor(red: 0.0, green: 1.0, blue: 0.0, alpha: 1.0).cgColor
dot.layer?.cornerRadius = dotSize / 2
root.addSubview(dot)

field.frame = NSRect(
    x: padLeft + dotSize + gap,
    y: (height - textHeight) / 2,
    width: textWidth,
    height: textHeight
)
root.addSubview(field)

panel.contentView = root
panel.alphaValue = 0
panel.orderFrontRegardless()

if ProcessInfo.processInfo.environment["SPACEHUD_DEBUG"] != nil {
    FileHandle.standardError.write(
        "spacehud: screen=\(screen.frame) visible=\(vf) window=\(panel.frame)\n"
            .data(using: .utf8)!)
}

// ── fade in, hold, fade out, quit ────────────────────────────────────────────
NSAnimationContext.runAnimationGroup({ ctx in
    ctx.duration = 0.09
    ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
    panel.animator().alphaValue = 1
}, completionHandler: {
    DispatchQueue.main.asyncAfter(deadline: .now() + hold) {
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.35
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        }, completionHandler: {
            NSApp.terminate(nil)
        })
    }
})

app.run()
