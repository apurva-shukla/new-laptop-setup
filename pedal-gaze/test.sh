#!/bin/bash
# Test the real model and matching code without starting the camera or touching the live profile.
set -euo pipefail
cd "$(dirname "$0")"
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
sed '/^if CommandLine.arguments.contains("--check")/,$d' main.swift > "$dir/main.swift"
cat >> "$dir/main.swift" <<'SWIFT'
let ui=UI()
let examples = [0.0, 1.0, 2.0].map { n in
  Array(repeating: Array(repeating: n, count: 7), count: 30)
}
var model = ReadingModel()
model.train(examples)
let frames = (0..<3).map { CGRect(x: $0*500, y: 100, width: 500, height: 500) }
let encoded = try JSONEncoder().encode(Profile(frames: frames, model: model))
let restored = try JSONDecoder().decode(Profile.self, from: encoded)
for i in examples.indices {
  let scores = restored.model.scores(examples[i][0])
  precondition(scores.firstIndex(of: scores.min()!) == i)
}
let windows = frames.enumerated().map { Target(pid: Int32($0.offset+10), frame:$0.element, name:"test") }
precondition(restored.resolve(windows.reversed())?.map{$0.window.pid} == [10,11,12])
precondition(restored.resolve(Array(windows.dropFirst())) == nil)
precondition(restored.resolve([]) == nil)
let other=Profile(frames:[frames[1]],model:model)
precondition(restored.updating([other,restored]).count == 2)
precondition(restored.updating([restored]).count == 1)
print("Profile round trip, scoring and layout checks passed")
SWIFT
swiftc -swift-version 5 -warnings-as-errors fields.swift guide.swift lifecycle.swift pedal.swift profile.swift "$dir/main.swift" -o "$dir/test"
"$dir/test"
