#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="$HOME/Applications/Studio Lav.app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
clang -Wall -Wextra -O2 -fobjc-arc -framework Cocoa -framework CoreAudio -framework AVFoundation StudioLav.m -o "$app/Contents/MacOS/StudioLav"
codesign --force --sign - "$app"
