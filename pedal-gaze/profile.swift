import Cocoa
import IOKit

func pluggedIn() -> Bool {
  let match = IOServiceMatching("IOUSBHostDevice") as NSMutableDictionary
  match["idVendor"] = 13651
  match["idProduct"] = 45057
  let device = IOServiceGetMatchingService(kIOMainPortDefault, match)
  guard device != 0 else { return false }
  IOObjectRelease(device)
  return true
}

struct Profile: Codable {
  let frames: [CGRect]
  let model: ReadingModel

  static let folder = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/Pedal Gaze")
  static let file = folder.appendingPathComponent("calibration-v1.json")

  static let library = folder.appendingPathComponent("layouts-v1.json")

  var valid: Bool {
    !frames.isEmpty && frames.count == model.data.count && model.scale.count == 7
      && model.scale.allSatisfy { $0 > 0 }
      && model.data.allSatisfy { !$0.isEmpty && $0.allSatisfy { $0.count == 7 } }
  }

  static func all() -> [Profile] {
    if let data = try? Data(contentsOf: library),
      let saved = try? JSONDecoder().decode([Profile].self, from: data),
      !saved.isEmpty && saved.allSatisfy({ $0.valid })
    {
      return saved
    }
    guard let data = try? Data(contentsOf: file),
      let old = try? JSONDecoder().decode(Profile.self, from: data), old.valid
    else { return [] }
    return [old]
  }

  func updating(_ profiles: [Profile]) -> [Profile] {
    let regions = frames.map { Target(pid: 0, frame: $0, name: "") }
    return [self]
      + profiles.filter { $0.frames.count != frames.count || $0.resolve(regions) == nil }
  }

  static func save(_ profiles: [Profile]) throws {
    try FileManager.default.createDirectory(
      at: Self.folder, withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    try JSONEncoder().encode(profiles).write(to: Self.library, options: .atomic)
  }

  // Bind geometry to live windows on every launch. PIDs and app names are ephemeral.
  func resolve(_ live: [Target]) -> [Aim]? {
    var result = [Aim]()
    for frame in frames {
      guard
        let w = live.first(where: {
          abs($0.frame.midX - frame.midX) < 45 && abs($0.frame.midY - frame.midY) < 45
            && abs($0.frame.width - frame.width) < 90 && abs($0.frame.height - frame.height) < 90
        })
      else { return nil }
      result.append(Aim(window: w))
    }
    return result
  }
}
