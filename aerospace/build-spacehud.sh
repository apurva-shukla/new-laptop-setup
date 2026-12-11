#!/usr/bin/env bash
# Rebuild the SpaceHUD binary from spacehud.swift.
set -euo pipefail
cd "$(dirname "$0")"

mkdir -p SpaceHUD.app/Contents/MacOS
swiftc -O -o SpaceHUD.app/Contents/MacOS/spacehud spacehud.swift
codesign --force --sign - SpaceHUD.app >/dev/null 2>&1 || true
echo "built: $(pwd)/SpaceHUD.app/Contents/MacOS/spacehud"
