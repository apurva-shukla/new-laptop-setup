#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
label=com.apurva.pedal-gaze
domain="gui/$(id -u)"
app="$HOME/Applications/Pedal Gaze.app"
plist="$HOME/Library/LaunchAgents/$label.plist"
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
if [[ ! -x "$app/Contents/MacOS/PedalGaze" || "${1:-}" == --rebuild ]]; then
  mkdir -p "$scratch/Pedal Gaze.app/Contents/MacOS"
  cp Info.plist "$scratch/Pedal Gaze.app/Contents/"
  swiftc -target arm64-apple-macosx15.0 -swift-version 5 -O *.swift -o "$scratch/Pedal Gaze.app/Contents/MacOS/PedalGaze"
  codesign --force --sign - "$scratch/Pedal Gaze.app"
  launchctl bootout "$domain/$label" 2>/dev/null || true
  mkdir -p "$app"
  ditto "$scratch/Pedal Gaze.app" "$app"
  codesign --verify "$app"
fi
launchctl bootout "$domain/$label" 2>/dev/null || true
p="$scratch/agent.plist"
plutil -create xml1 "$p"
plutil -insert Label -string "$label" "$p"
plutil -insert ProgramArguments -json '[]' "$p"
plutil -insert ProgramArguments.0 -string "$app/Contents/MacOS/PedalGaze" "$p"
plutil -insert KeepAlive -bool YES "$p"
plutil -insert StandardErrorPath -string "$HOME/Library/Logs/PedalGaze.log" "$p"
cp "$p" "$plist"
launchctl bootstrap "$domain" "$plist"
