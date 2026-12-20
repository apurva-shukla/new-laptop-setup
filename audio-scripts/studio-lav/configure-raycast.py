"""Set the device order for Raycast Dictation, leaving other preferences alone."""
import plistlib
import subprocess as sp
import time
import sys

domain = "com.raycast.macos"
studio = "com.apurva.studio-lav.input"
cable = "BlackHole2ch_UID"
order = "RaycastDictationInputDevicePriorityOrder"
excluded = "RaycastDictationExcludedInputDeviceIDs"
selected = "RaycastDictationSelectedInputDeviceID"
system = "RaycastDictationUseSystemDefaultInput"

def prefs():
    return plistlib.loads(sp.check_output(["defaults", "export", domain, "-"]))

def write(key, kind, *values):
    sp.run(["defaults", "write", domain, key, kind, *values], check=True)

def running():
    return sp.run(["pgrep", "-xq", "Raycast"]).returncode == 0

if studio not in prefs().get(order, []):
    sys.exit("Wait for Studio Lav to appear in Raycast before configuring.")
restart = running()
if restart:
    sp.run(["osascript", "-e", 'tell application "Raycast" to quit'], check=False)
    for _ in range(50):
        if not running():
            break
        time.sleep(.1)
    else:
        sys.exit("Please close Raycast before changing the microphone order.")
try:
    old = prefs()
    priority = [studio] + [x for x in old[order] if x != studio]
    blocked = [x for x in old.get(excluded, []) if x not in (studio, cable)] + [cable]
    write(order, "-array", *priority)
    write(excluded, "-array", *blocked)
    write(system, "-bool", "false")
    write(selected, "-string", studio)
    # A disconnected aggregate can leave Raycast reusing an invalid stream.
    write("RaycastDictationMicrophoneWarmMode", "-string", "off")
finally:
    if restart:
        sp.run(["open", "-g", "-a", "Raycast"], check=True)
