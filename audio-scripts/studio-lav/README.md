# Studio Lav

Raycast Dictation uses Studio Lav first. The login service processes the DCMT USB
Lavalier Microphone at 48 kHz, applies an 80 Hz Butterworth high-pass filter
(12 dB/octave) and trims the signal by 3 dB. It sends mono to both channels
of BlackHole 2ch and publishes a removable Core Audio aggregate named Studio Lav.
Reserve BlackHole 2ch for this route. Other apps using that cable can receive
the mic or mix their output into dictation.

The microphone stays open while the lav is connected, including between
dictations. The service processes audio in memory and saves no recordings.
It checks for device changes every second. Disconnecting the lav stops
processing and removes Studio Lav. Raycast excludes the permanent BlackHole
device and keeps the other microphones in their existing order. This does
not change macOS input or output defaults.

## Install on a new Mac

1. Install Xcode Command Line Tools, Python 3, and Raycast. Install
   [BlackHole 2ch](https://github.com/ExistentialAudio/BlackHole) with
   `brew install --cask blackhole-2ch` or its signed installer. Restart if needed.
2. Connect the lav, open Raycast and set both the lav and BlackHole 2ch to
   48 kHz in Audio MIDI Setup if necessary.
3. From this folder run `./install.sh`. Allow microphone access for Studio Lav.
   Check `tail ~/Library/Logs/StudioLav.log` for the ready message.
4. In Raycast Settings → Dictation → Microphone, turn off Use System Default,
   move Studio Lav to the top and exclude BlackHole 2ch. Set Keep Microphone
   Warm to Off so Raycast opens a fresh stream after device changes.
   Alternatively run
   `python3 configure-raycast.py` once. It restarts Raycast and writes these
   preferences directly. Verify the order after Raycast updates.
5. Test dictation, unplug the lav, and verify the next available mic takes over.
   Reconnect to restore Studio Lav. No AirPods processing is configured.
   Measure the office microphone separately before adding a profile.

## Maintenance

Rebuild with `./install.sh` after source changes. macOS may request mic access
again. To test the response without using a microphone, run
`clang -O2 test-filter.c -o /tmp/studio-lav-test && /tmp/studio-lav-test`.

Stop until the next login with
`launchctl bootout "gui/$(id -u)/com.apurva.studio-lav"`.
To resume, run
`launchctl bootstrap "gui/$(id -u)" "$HOME/Library/LaunchAgents/com.apurva.studio-lav.plist"`.
To disable permanently, stop the agent and move its plist out of LaunchAgents.
If Raycast is silent, select the raw lav directly and check the sample rates,
microphone permission, and service log.
