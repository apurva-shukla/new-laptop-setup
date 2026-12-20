# BetterTouchTool Setup

## Back up the preset

After bootstrap, the `com.apurva.btt-export` LaunchAgent exports the Apurva preset
and general settings hourly while BetterTouchTool is running. Git commits and
pushes are manual. To capture changes immediately, run from the repo root

```sh
bin/btt-export
git diff -- bettertouchtool/my-preset.bttpreset
git commit -m "Update BetterTouchTool preset" -- bettertouchtool/my-preset.bttpreset
git push
```

## After Reset - Import

1. Install BTT from https://folivora.ai (not Homebrew — see below)
2. Create a local license file from template:
   - `cp bettertouchtool.bttlicense.example bettertouchtool.bttlicense`
   - Fill in your real license values
3. Open BTT and activate with the local license file
4. Go to **Presets** → **Import Preset**
5. Select your `.bttpreset` file
   - Or from the CLI: `osascript -e 'tell application "BetterTouchTool" to import_preset "'"$PWD"'/my-preset.bttpreset"'`

## FootSwitch and Raycast Dictation

Run the repo bootstrap to link `~/bin/foot-enter`. The helper builds on first
use with Xcode Command Line Tools. Grant BetterTouchTool Accessibility access.
Set Raycast Dictate to Hyper Return (⌃⌥⇧⌘↩), paste to the active app, and
leave Auto Submit disabled. Test in an empty TextEdit document first.

- Tap A to start. With [Pedal Gaze](../pedal-gaze/README.md) running and
  calibrated, A first focuses the highlighted app. Tap A again to finish
  and review without moving focus.
- Tap B while the recording pill is visible to finish and submit
  after the paste. This can send messages or execute commands.
- Without the pill, B submits immediately. In both cases B sends ⌘Return
  in Codex and plain Return elsewhere. Regular A and B keys still type letters.

The helper recognizes Raycast's 120 × 36 point window at layer 101. If
Raycast changes its UI, B may submit prematurely during recording.
Check again after updates. Run `~/bin/foot-enter --test` for an idle check.
For a recording test, temporarily append ` --test` to the BTT action.
Test mode stops dictation but suppresses Return.

During recording the helper waits up to 15 seconds for the pill to disappear,
a clipboard change, and a stable change in the same focused text field.
If focus moves or the field cannot be read, review the paste and press B
manually. The helper exits after each press and does not save dictated text.

If you replace the pedal, re-record both FootSwitch shortcuts with the new
pedal. Keep “Works on keyboards with same type as used for recording”
selected under Trigger Conditions.

## License

`bettertouchtool.bttlicense` (local, ignored by git) - copy to `~/Library/Application Support/BetterTouchTool/`

## Don't Install via Homebrew

BTT warns against Homebrew installs. `brew upgrade --greedy` / `brew reinstall` delete and replace the app, which can
silently invalidate its Accessibility permission — and then a permission dialog can freeze all mouse/keyboard input.

- Update BTT only with its built-in updater
- If BTT was ever reinstalled by Homebrew: quit BTT, remove and re-add it in
  System Settings → Privacy & Security → Accessibility, then relaunch
