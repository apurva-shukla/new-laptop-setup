import Cocoa

// Collect independent, non-overlapping short averages as prototypes.
struct ReadingModel: Codable {
  var data = [[Vector]]()
  var scale = [Double]()
  mutating func train(_ rows: [[Vector]]) {
    data = rows.map { row in
      let width = min(5, max(1, row.count / 5))
      return stride(from: 0, through: row.count - width, by: width).map {
        mean(Array(row[$0..<$0 + width]))
      }
    }
    let floor = [0.075, 0.04, 0.030, 0.025, 0.020, 0.018, 0.018]
    let centers = data.map(mean)
    scale = floor.indices.map { j in
      var total = 0.0
      for i in data.indices {
        for v in data[i] {
          let d = v[j] - centers[i][j]
          total += d * d / Double(data[i].count)
        }
      }
      return max(floor[j], sqrt(total / Double(data.count)))
    }
  }
  func scores(_ x: Vector) -> [Double] {
    data.map { row in
      let ds = row.map { v -> Double in
        var s = 0.0
        for i in scale.indices {
          let d = (v[i] - x[i]) / scale[i]
          s += d * d * ([3, 4, 6].contains(i) ? 0.05 : 1.0)
        }
        return s
      }.sorted()
      let n = min(3, ds.count)
      return ds.prefix(n).reduce(0, +) / Double(n)
    }
  }
}
func speak(_ words: String) {
  let p = Process()
  p.executableURL = URL(fileURLWithPath: "/usr/bin/say")
  p.arguments = ["-r", "195", words]
  try? p.run()
}
extension UI {
  func step() {
    samples = []
    current = -1
    start = now
    lastSample = 0
    elapsed = 0
    let a = points[order[idx]]
    let name = a.name
    status.stringValue = "Read " + name + "  •  Follow the blue outline"
    box.contentView!.layer!.borderColor = NSColor.systemBlue.cgColor
    show(box, a.region.insetBy(dx: 5, dy: 5))
    print("Read", name, idx + 1, "of", order.count)
    speak(name)
  }
  func collect(_ v: Vector) {
    guard now - start > 1.8 else { return }
    let id = order[idx]
    let testing = idx >= points.count
    let duration = testing ? 2.0 : 3.0
    if lastSample > 0 { elapsed += min(0.15, now - lastSample) }
    lastSample = now
    samples.append(v)
    if testing && samples.count >= 6 {
      let pick = classify(mean(Array(samples.suffix(6))))
      counts[id][pick] += 1
    }
    guard elapsed >= duration, samples.count >= 15 else { return }
    if !testing { rows[id] = samples }
    print("Captured", samples.count, "frames", id)
    idx += 1
    if idx == points.count { model.train(rows) }
    if idx < order.count {
      step()
      return
    }
    for i in points.indices where counts[i].reduce(0, +) > 0 {
      NSLog("Region %ld: %ld of %ld", i, counts[i][i], counts[i].reduce(0, +))
    }
    samples = []
    current = -1
    box.orderOut(nil)
    box.contentView!.layer!.borderColor = mint.cgColor
    message("Ready • A to focus and dictate")
    let saved = Profile(frames: points.map { $0.region }, model: model)
    profile = saved
    rows = []
    do {
      try saved.save()
      NSLog("Saved %ld calibrated regions", points.count)
      controls.orderOut(nil)
      speak("Done. Pedal ready.")
    } catch {
      NSLog("Calibration save failed: %@", error.localizedDescription)
      speak("Unable to save calibration")
    }
  }
  func classify(_ m: Vector) -> Int {
    let scores = model.scores(m)
    let i = scores.indices.min(by: { scores[$0] < scores[$1] })!
    if current < 0 || scores[i] + 0.6 < scores[current] { current = i }
    return current
  }
}
