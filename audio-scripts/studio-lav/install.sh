#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
label=com.apurva.studio-lav
domain="gui/$(id -u)"
plist="$HOME/Library/LaunchAgents/$label.plist"
mkdir -p "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
launchctl bootout "$domain/$label" 2>/dev/null || true
./build.sh
plutil -create xml1 "$plist"
plutil -insert Label -string "$label" "$plist"
plutil -insert ProgramArguments -json '[]' "$plist"
plutil -insert ProgramArguments.0 -string "$HOME/Applications/Studio Lav.app/Contents/MacOS/StudioLav" "$plist"
plutil -insert KeepAlive -bool YES "$plist"
plutil -insert StandardErrorPath -string "$HOME/Library/Logs/StudioLav.log" "$plist"
launchctl bootstrap "$domain" "$plist"
