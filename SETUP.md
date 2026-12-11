# New Laptop Setup

## Order of Operations

1. **Install Homebrew** (also installs the Xcode command line tools, which include git)
   ```bash
   /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
   eval "$(/opt/homebrew/bin/brew shellenv)"
   ```

2. **Clone this repo**
   ```bash
   mkdir -p ~/code/personal && cd ~/code/personal
   git clone https://github.com/apurva-shukla/new-laptop-setup.git
   cd new-laptop-setup
   ```

3. **Run idempotent bootstrap** (installs Homebrew packages, including pyenv, nvm, uv and gcloud)
   ```bash
   chmod +x ./bootstrap.sh
   ./bootstrap.sh
   ```
   - Re-running this is safe.
   - Use `./bootstrap.sh --skip-brew` to avoid package installs.
   - Use `./bootstrap.sh --skip-services` to avoid starting services.

4. **Add local secrets (one-time)**
   ```bash
   # bootstrap creates these files if missing
   $EDITOR raycast/config.json
   $EDITOR bettertouchtool/bettertouchtool.bttlicense
   ```
   Then fill in your real values locally. These files are ignored by git.

5. **Apply macOS defaults**
   ```bash
   chmod +x ./macos-defaults.sh
   ./macos-defaults.sh                    # faster animations and key repeat
   ./macos-defaults.sh --allow-insecure   # also disables Gatekeeper (review first)
   ```
   Then log out and back in for key repeat. Turn on Reduce Transparency by hand in
   System Settings → Accessibility → Display (scripts can't change it).

6. **Read secret rotation checklist if migrating from old repo state**
   - `SECURITY-ROTATION.md`

## Moving from an old Mac

**On the old Mac, before wiping it:**
1. Commit and push every repo in `~/code` (look for uncommitted files and local commits that were never pushed).
2. Copy these to a USB drive or send them by AirDrop. Never put them in git: `~/.ssh/`, `~/.modal.toml`, `~/.snowsql/config`, `~/code/modal/modal-etl/rsa_key.p8`.
3. `defaults export com.apple.dock ~/Desktop/dock.plist` saves the Dock layout. Optional.

**On the new Mac, after step 3 above (bootstrap):**
1. Clone repos to the same paths (`~/code/modal/...`).
2. Log in again: `claude` → `/login`, Codex, `gh auth login`, `gcloud auth login`, `modal token new` (or restore `~/.modal.toml`), 1Password, Raycast, Slack.
3. App Store and IT-managed apps don't come from Homebrew: Keynote, Pages, Numbers, GarageBand, iMovie, Okta Verify, Falcon, Iru Self Service.

## Google MCP servers (personal + work)

Two OpenCode MCP servers, one repo and one build:

| Instance | Account | Config dir | Chrome profile |
|---|---|---|---|
| `personal-google` | apurvashukla.nlsiu@gmail.com | `~/.config/personal-google-mcp` | `Profile 2` (Personal) |
| `work-google` | apurva@modal.com | `~/.config/work-google-mcp` | `Profile 1` (Work) |

They are the same binary (`personal-google-mcp/dist/index.js`) and differ only by `PERSONAL_GOOGLE_CONFIG_DIR` and `PERSONAL_GOOGLE_EXPECTED_EMAIL`. The server rejects any token whose email does not match its instance, so a wrong-account consent cannot poison the other instance.

Install / repair:

```sh
scripts/setup-google-mcp.sh          # clones, builds, imports clients, writes opencode.json
scripts/google-mcp-auth.sh personal  # consent in the Personal Chrome profile
scripts/google-mcp-auth.sh work      # consent in the Work Chrome profile
```

Per-machine state lives in `~/.config/{personal,work}-google-mcp/`: `client.json` (OAuth client) and `credentials.env` (client secret + refresh token, mode 0600). Re-authorize on a new machine instead of copying `credentials.env`.

Never point these entries at `/Users/<old-user>/...`; `setup-google-mcp.sh` writes `$HOME`-based paths, which is how the work-google server broke after the Air → Pro migration.

## Manual Install Apps (not available via Homebrew)

- **DaVinci Resolve** - https://www.blackmagicdesign.com/products/davinciresolve
- **Affinity Suite** - https://affinity.serif.com
- **Cold Turkey Blocker** - https://getcoldturkey.com
- **Jabra Direct** - https://www.jabra.com/software-and-services/jabra-direct
