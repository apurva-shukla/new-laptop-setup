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

  func save() throws {
    try FileManager.default.createDirectory(
      at: Self.folder, withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    try JSONEncoder().encode(self).write(to: Self.file, options: .atomic)
  }

  static func load() -> Profile? {
    guard let raw = try? Data(contentsOf: file),
      let profile = try? JSONDecoder().decode(Profile.self, from: raw),
      !profile.frames.isEmpty, profile.frames.count == profile.model.data.count,
      profile.model.scale.count == 7, profile.model.scale.allSatisfy({ $0 > 0 }),
      profile.model.data.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.count == 7 } })
    else { return nil }
    return profile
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
