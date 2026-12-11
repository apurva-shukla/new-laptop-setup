#!/bin/bash
# Start an interactive Google consent flow for one MCP instance and open it in
# that instance's Chrome profile.
#
#   scripts/google-mcp-auth.sh personal|work
#
# Env overrides:
#   GOOGLE_MCP_REPO                   default ~/code/personal-code/personal-google-mcp
#   GOOGLE_MCP_PERSONAL_CHROME_PROFILE default "Profile 2"  (personal Chrome)
#   GOOGLE_MCP_WORK_CHROME_PROFILE     default "Profile 1"  (work Chrome)
#
# The consent URL opens with login_hint already set to the instance's account, so
# Google preselects it. If the wrong account does consent, the server refuses the
# token (auth.ts compares the returned email to PERSONAL_GOOGLE_EXPECTED_EMAIL),
# so a mismatched profile cannot poison an instance.
set -euo pipefail

case "${1:-}" in
  personal)
    NAME=personal
    DIR="$HOME/.config/personal-google-mcp"
    EMAIL="${GOOGLE_MCP_PERSONAL_EMAIL:-apurvashukla.nlsiu@gmail.com}"
    PROFILE="${GOOGLE_MCP_PERSONAL_CHROME_PROFILE:-Profile 2}"
    ;;
  work)
    NAME=work
    DIR="$HOME/.config/work-google-mcp"
    EMAIL="${GOOGLE_MCP_WORK_EMAIL:-apurva@modal.com}"
    PROFILE="${GOOGLE_MCP_WORK_CHROME_PROFILE:-Profile 1}"
    ;;
  *)
    echo "usage: $0 personal|work" >&2
    exit 2
    ;;
esac

REPO="${GOOGLE_MCP_REPO:-$HOME/code/personal-code/personal-google-mcp}"
chmod 700 "$DIR" 2>/dev/null || true

# The login command writes the consent URL to login-url.txt, then waits.
PERSONAL_GOOGLE_CONFIG_DIR="$DIR" PERSONAL_GOOGLE_EXPECTED_EMAIL="$EMAIL" \
  node "$REPO/dist/cli.js" login &
LOGIN_PID=$!

URL_FILE="$DIR/login-url.txt"
for _ in $(seq 1 30); do
  [ -s "$URL_FILE" ] && break
  sleep 0.5
done

if [ ! -s "$URL_FILE" ]; then
  echo "No consent URL appeared; check $DIR and the login output." >&2
  exit 1
fi

echo "Opening consent for $EMAIL in Chrome profile '$PROFILE'…"
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
  --profile-directory="$PROFILE" "$(cat "$URL_FILE")" >/dev/null 2>&1 &

wait "$LOGIN_PID"
