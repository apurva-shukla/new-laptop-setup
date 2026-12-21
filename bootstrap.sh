#!/usr/bin/env bash

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"

usage() {
  cat <<'EOF'
Usage: ./bootstrap.sh [--skip-brew] [--skip-services]

Idempotent setup for this repository:
- installs Homebrew dependencies (optional)
- creates/updates symlinks
- adds one-time includes for zshrc and gitconfig
- creates local secret files from templates when missing
- starts Herdr and desktop services (optional)
EOF
}

SKIP_BREW=false
SKIP_SERVICES=false

for arg in "$@"; do
  case "$arg" in
    --skip-brew)
      SKIP_BREW=true
      ;;
    --skip-services)
      SKIP_SERVICES=true
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $arg" >&2
      usage
      exit 1
      ;;
  esac
done

link_item() {
  local src="$1"
  local dst="$2"
  mkdir -p "$(dirname "$dst")"
  ln -sfn "$src" "$dst"
  echo "Linked $dst -> $src"
}

append_if_missing() {
  local target_file="$1"
  local line="$2"
  touch "$target_file"
  if ! grep -Fqx "$line" "$target_file"; then
    printf '\n%s\n' "$line" >> "$target_file"
    echo "Updated $target_file"
  fi
}

copy_if_missing() {
  local src="$1"
  local dst="$2"
  if [ ! -f "$dst" ]; then
    cp "$src" "$dst"
    echo "Created $dst from template"
  fi
}

echo "Repository: $REPO_DIR"

if [ "$SKIP_BREW" = false ]; then
  if command -v brew >/dev/null 2>&1; then
    brew bundle --file "$REPO_DIR/Brewfile"
  else
    echo "Homebrew not found. Skipping brew bundle."
  fi
fi

mkdir -p "$CONFIG_HOME"
mkdir -p "$HOME/Library/LaunchAgents"

link_item "$REPO_DIR/aerospace" "$CONFIG_HOME/aerospace"

# Compile the workspace-change HUD (spacehud.swift -> SpaceHUD.app).
if command -v swiftc >/dev/null 2>&1; then
  (cd "$REPO_DIR/aerospace" && ./build-spacehud.sh >/dev/null) \
    || echo "warning: could not build the AeroSpace SpaceHUD"
fi
link_item "$REPO_DIR/ghostty" "$CONFIG_HOME/ghostty"
link_item "$REPO_DIR/herdr/config.toml" "$CONFIG_HOME/herdr/config.toml"
link_item "$REPO_DIR/herdr/config-gpui.local.toml" "$CONFIG_HOME/herdr/config-gpui.local.toml"
link_item "$REPO_DIR/zed/settings.json" "$CONFIG_HOME/zed/settings.json"
link_item "$REPO_DIR/zed/keymap.json" "$CONFIG_HOME/zed/keymap.json"
link_item "$REPO_DIR/starship/starship.toml" "$CONFIG_HOME/starship.toml"
link_item "$REPO_DIR/tmux/tmux.conf" "$HOME/.tmux.conf"
for script in "$REPO_DIR"/bin/*; do
  link_item "$script" "$HOME/bin/$(basename "$script")"
done

append_if_missing "$HOME/.zshrc" "source \"$REPO_DIR/zshrc\""

if [ -f "$HOME/.gitconfig" ]; then
  if ! grep -Fq "$REPO_DIR/gitconfig" "$HOME/.gitconfig"; then
    cat >> "$HOME/.gitconfig" <<EOF

[include]
    path = $REPO_DIR/gitconfig
EOF
    echo "Updated $HOME/.gitconfig"
  fi
else
  cat > "$HOME/.gitconfig" <<EOF
[include]
    path = $REPO_DIR/gitconfig
EOF
  echo "Created $HOME/.gitconfig"
fi

copy_if_missing "$REPO_DIR/raycast/config.example.json" "$REPO_DIR/raycast/config.json"
copy_if_missing "$REPO_DIR/bettertouchtool/bettertouchtool.bttlicense.example" "$REPO_DIR/bettertouchtool/bettertouchtool.bttlicense"

# Free ctrl-left/right for AeroSpace: turn off Mission Control's
# "Move left/right a space" shortcuts (79-82), which macOS enables by default.
for hotkey in 79 80 81 82; do
  defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys \
    -dict-add "$hotkey" '<dict><key>enabled</key><false/></dict>'
done
/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u || true
echo "Disabled Mission Control ctrl-arrow space shortcuts"

if [ "$SKIP_SERVICES" = false ]; then
  if command -v herdr >/dev/null 2>&1; then
    brew services start herdr || true
  fi

  # Hourly export of the BTT preset into this repo (see bin/btt-export).
  btt_agent="$HOME/Library/LaunchAgents/com.apurva.btt-export.plist"
  cp "$REPO_DIR/launchagents/com.apurva.btt-export.plist" "$btt_agent"
  launchctl bootout "gui/$(id -u)" "$btt_agent" 2>/dev/null || true
  launchctl bootstrap "gui/$(id -u)" "$btt_agent"
  echo "Loaded $btt_agent"

  # Use the existing local Raycast MCP configuration, never a tracked token.
  raycast_agent="$HOME/Library/LaunchAgents/com.apurva.raycast-export.plist"
  cp "$REPO_DIR/launchagents/com.apurva.raycast-export.plist" "$raycast_agent"
  launchctl bootout "gui/$(id -u)" "$raycast_agent" 2>/dev/null || true
  launchctl bootstrap "gui/$(id -u)" "$raycast_agent"
  echo "Loaded $raycast_agent"
fi

echo "Done."
