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

After importing, test in a blank text document. The regular keyboard should
type `a` and `b`. FootSwitch A sends Hyper Return (⌃⌥⇧⌘↩) for voice commands.
FootSwitch B sends plain Return in every app, so it can submit messages or
run terminal commands.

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
