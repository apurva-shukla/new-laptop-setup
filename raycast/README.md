# Raycast settings

[settings.json](settings.json) is a readable reference for rebuilding this setup. Raycast cannot import this JSON. For a full restore, keep a separate encrypted export from Raycast’s Export Settings & Data command outside this public repository.

## Reconstruct the setup

1. Install Raycast and the Store extensions listed as publisher/name in `extensions`. Sign in to each separately.
2. In Raycast Settings, match the general preferences and global hotkey. A literal space after ⌥ means Option-Space.
3. In Extensions, find each command by group and title. Set its alias and hotkey. ⌃ is Control, ⌥ is Option, ⇧ is Shift and ⌘ is Command. For entries marked `unresolvedKey`, check the original Mac before assigning anything. The API returned a question mark for the key. At initial setup, Clipboard History used Hyper and equals, and Ask Clipboard used Hyper and minus. Hyper means all four modifiers.
4. Match the Dictation, Clipboard History and Window Management preferences. Check custom layouts and the separator for sequential paste manually. The settings API did not provide those details.
5. For custom vocabulary, instructions, microphone choices and style filters, consult `~/Library/Application Support/Raycast Backup/private.json` on the original Mac. Transfer that file separately if needed. Device IDs can change on a new machine. This local plaintext file is outside Git and will be lost if the Mac is lost without another backup.

## Trace a setting

The exporter reads the local Raycast MCP server using the existing Raycast entry in `~/.codex/config.toml` (loopback port 8267, HTTP Authorization header). Keep that credential out of Git. It reads general, internal-extension and command rows from search-settings, joins aliases and hotkeys by command ID, and records display names in the public file. The private file retains command IDs. Installed extensions and styles come from the Store and Dictation tools. Microphone preferences come from the com.raycast.macos defaults domain.

Run `/opt/homebrew/bin/python3 bin/raycast-export` before and after changing one setting, then inspect `git diff -- raycast/settings.json`. Compare the private file separately if needed. To trace a missing preference, check its type and ID in search-settings and the selected defaults keys in the script. Avoid committing raw responses or full defaults dumps.

## Schedule

Bootstrap installs Python 3.11+ via Homebrew, links the script into ~/bin and loads com.apurva.raycast-export at login and every 3,600 seconds. Raycast and its local MCP server must be running. Check with `launchctl print gui/$(id -u)/com.apurva.raycast-export`. If the service is unavailable the exporter exits unsuccessfully and retries on its next scheduled run.

The job refreshes local files only. Review command names, aliases and extension names for private information before committing any future changes. No clipboard contents, chat history or authentication headers are selected for export.
