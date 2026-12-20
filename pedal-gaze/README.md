# Pedal Gaze

Look at the desired app and check the electric green outline. Tap FootSwitch A to
activate the outlined window and start Raycast Dictation. Moving your gaze
alone leaves focus unchanged. A second A stops and pastes in place. B uses
the existing [submit helper](../bettertouchtool/README.md).

When there is one accessible input, the app tries to focus it. Rex and
windows with multiple inputs keep their existing insertion point. Check the
caret before submitting. The estimate uses face and pupil landmarks, so
head position, glasses reflections, and camera placement affect accuracy.

## Install

1. Install Xcode Command Line Tools. Set up the repo's BetterTouchTool preset
   and Raycast Dictate hotkey (Hyper Return). Connect the FootSwitch
   (USB 3553:b001) and Insta360 Link 2C. This version expects two side-by-side
   2560 × 1440 displays in macOS points, primary on the right.
2. From the repo root, run `./pedal-gaze/install.sh`. This installs
   `~/Applications/Pedal Gaze.app` and a user LaunchAgent. Grant Camera
   and Accessibility permission to Pedal Gaze. If switching from the older
   direct A binding in the same preset, run `python3 pedal-gaze/connect.py`.
   The exported preset already contains the binding.
3. Arrange one visible window per app in a tiled layout. Close System
   Settings and choose Start guided reading. Read inside the electric green outline
   and follow the spoken cues. The second pass checks accuracy. After
   "Done", the electric green outline is your predicted target.
4. Test with A twice on an empty draft. Use the Gaze menu to pause,
   resume, or recalibrate. Pausing releases the camera. When no calibration
   matches, A uses ordinary dictation in the current app. Starting dictation
   during calibration is disabled.

## Local state

The login agent checks for the desk and pedal once per second. It releases
the camera on unplug and waits for the pedal to return. Video stays in
memory. The **Gaze** menu shows a green eye during tracking. Open it to
see the target app. A label explains other states, including **Access**
for Accessibility permission and **Calibrate** for an unfamiliar layout.
If the outline disappears after moving windows, restore the previous
arrangement or choose **Gaze → Calibrate** to teach it a new one.

Each layout keeps its own window geometry, averaged landmark features and
scales. Calibration stays local in
`~/Library/Application Support/Pedal Gaze/layouts-v1.json`. The first launch
also reads the original `calibration-v1.json` if there is no layout library.
The app matches positions when windows move or apps restart. Recalibrating
updates just the matching layout. To reset everything, move both files out
of that folder while the service is stopped.

## Maintenance

- Run `./pedal-gaze/install.sh --rebuild` after code changes. macOS may ask
  for permissions again after a rebuild. Normal installs reuse the binary.
- Check `~/Library/Logs/PedalGaze.log` for camera and profile status.
  Run `"$HOME/Applications/Pedal Gaze.app/Contents/MacOS/PedalGaze" --check`
  to inspect pedal presence and the saved region count without camera access.
- To uninstall, run `python3 pedal-gaze/connect.py --restore` for the original
  A binding, then `launchctl bootout "gui/$(id -u)/com.apurva.pedal-gaze"`.
  Move `~/Library/LaunchAgents/com.apurva.pedal-gaze.plist` and
  `~/Applications/Pedal Gaze.app` to the Trash.
