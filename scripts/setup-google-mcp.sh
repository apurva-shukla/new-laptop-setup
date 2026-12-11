#!/bin/bash
# Install / repair both Google MCP instances (personal + work) for OpenCode.
#
# Idempotent. One checkout and one build back both accounts; they differ only by
# PERSONAL_GOOGLE_CONFIG_DIR and PERSONAL_GOOGLE_EXPECTED_EMAIL. The server
# rejects any token whose email does not match its instance, so the two never
# cross-contaminate.
#
# Usage:
#   scripts/setup-google-mcp.sh
#
# Env overrides:
#   GOOGLE_MCP_REPO            repo checkout (default ~/code/personal-code/personal-google-mcp)
#   GOOGLE_MCP_PERSONAL_EMAIL  default apurvashukla.nlsiu@gmail.com
#   GOOGLE_MCP_WORK_EMAIL      default apurva@modal.com
#   GOOGLE_MCP_PERSONAL_CLIENT path to desktop OAuth client JSON for personal
#   GOOGLE_MCP_WORK_CLIENT     path to desktop OAuth client JSON for work
#   OPENCODE_CONFIG            default ~/.config/opencode/opencode.json
set -euo pipefail

REPO="${GOOGLE_MCP_REPO:-$HOME/code/personal-code/personal-google-mcp}"
PERSONAL_EMAIL="${GOOGLE_MCP_PERSONAL_EMAIL:-apurvashukla.nlsiu@gmail.com}"
WORK_EMAIL="${GOOGLE_MCP_WORK_EMAIL:-apurva@modal.com}"
OPENCODE_CONFIG="${OPENCODE_CONFIG:-$HOME/.config/opencode/opencode.json}"
PERSONAL_DIR="$HOME/.config/personal-google-mcp"
WORK_DIR="$HOME/.config/work-google-mcp"
REMOTE="https://github.com/apurva-shukla/personal-google-mcp.git"

say() { printf '%s\n' "$*"; }

# node: prefer the Homebrew bottle, which is what the MCP entries hardcode.
NODE_BIN="$(command -v node || true)"
[ -x /opt/homebrew/bin/node ] && NODE_BIN=/opt/homebrew/bin/node
if [ -z "$NODE_BIN" ]; then
  say "ERROR: node not found. Install Node 22+ (brew install node) and re-run."
  exit 1
fi
NODE_DIR="$(dirname "$NODE_BIN")"
export PATH="$NODE_DIR:$PATH"
say "node: $("$NODE_BIN" -v) at $NODE_BIN"

if [ ! -d "$REPO/.git" ]; then
  say "cloning $REMOTE -> $REPO"
  mkdir -p "$(dirname "$REPO")"
  git clone "$REMOTE" "$REPO"
fi

say "building $REPO"
( cd "$REPO" && npm ci --silent && npm run build )

# Per-instance state directories.
install -d -m 700 "$PERSONAL_DIR" "$WORK_DIR"

import_client() { # <name> <dir> <email> <source-json>
  local name="$1" dir="$2" email="$3" src="${4:-}"
  if [ -f "$dir/credentials.env" ] && [ -f "$dir/client.json" ]; then
    say "$name: already configured (leaving credentials alone)"
    return 0
  fi
  if [ -z "$src" ]; then
    # Fall back to the usual Downloads location for a Desktop OAuth client.
    src="$(ls -t "$HOME"/Downloads/client_secret*.json 2>/dev/null | head -1 || true)"
  fi
  if [ -z "$src" ] || [ ! -f "$src" ]; then
    say "$name: SKIPPED - no desktop OAuth client JSON found."
    say "        download one (Google Cloud Console > Credentials > Desktop app)"
    say "        then: GOOGLE_MCP_${name^^}_CLIENT=/path/to/client_secret.json $0"
    return 0
  fi
  say "$name: importing client from $src"
  ( cd "$REPO" && PERSONAL_GOOGLE_CONFIG_DIR="$dir" PERSONAL_GOOGLE_EXPECTED_EMAIL="$email" \
      "$NODE_BIN" dist/cli.js import-client "$src" )
}

import_client personal "$PERSONAL_DIR" "$PERSONAL_EMAIL" "${GOOGLE_MCP_PERSONAL_CLIENT:-}"
import_client work     "$WORK_DIR"     "$WORK_EMAIL"     "${GOOGLE_MCP_WORK_CLIENT:-}"

# Point OpenCode at both instances with this machine's paths.
say "updating $OPENCODE_CONFIG"
"$NODE_DIR/node" - "$OPENCODE_CONFIG" "$REPO" "$PERSONAL_DIR" "$WORK_DIR" "$PERSONAL_EMAIL" "$WORK_EMAIL" "$NODE_BIN" <<'PY'
import json, os, shutil, sys, time
cfg, repo, pdir, wdir, pemail, wemail, node = sys.argv[1:8]
os.makedirs(os.path.dirname(cfg), exist_ok=True)
data = {}
if os.path.exists(cfg):
    shutil.copy2(cfg, cfg + '.bak-' + time.strftime('%Y%m%d-%H%M%S'))
    data = json.load(open(cfg))
servers = data.setdefault('mcp', {}).setdefault('servers', {})
dist = os.path.join(repo, 'dist', 'index.js')
for name, d, email in (('personal-google', pdir, pemail), ('work-google', wdir, wemail)):
    servers[name] = {
        'type': 'local',
        'command': [node, dist],
        'environment': {'PERSONAL_GOOGLE_CONFIG_DIR': d, 'PERSONAL_GOOGLE_EXPECTED_EMAIL': email},
    }
json.dump(data, open(cfg, 'w'), indent=2)
open(cfg, 'a').write('\n')
print('wrote', cfg)
PY

cat <<EOF

Next: authorize each account in its own Chrome profile.
  scripts/google-mcp-auth.sh personal
  scripts/google-mcp-auth.sh work
Then check both:
  cd "$REPO" && npm run status
EOF
