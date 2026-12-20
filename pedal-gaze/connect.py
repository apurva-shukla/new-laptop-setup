"""Connect only the existing FootSwitch A action; retain Hyper Return when Pedal Gaze is offline."""

import json, subprocess, sys, shlex


def btt(command):
    return subprocess.check_output(
        ["osascript", "-e", 'tell application "BetterTouchTool" to ' + command],
        text=True,
    )


trigger = "A05BA7C9-50F2-4686-B603-71EAF93CD0B2"


def current():
    t = json.loads(btt('get_trigger "' + trigger + '"'))
    assert (
        t["BTTShortcutScope"] == 1
        and t["BTTShortcutKeyboardType"] == 13907
        and t["BTTShortcutKeyCode"] == 0
    )
    [a] = t["BTTActionsToExecute"]
    assert a["BTTUUID"] == "2553BB97-BEF3-45ED-A830-9DEE3A5885CA"
    return a


original = {"BTTPredefinedActionType": 264, "BTTShortcutToSend": "55,56,58,59,36"}
fallback = 'tell application "BetterTouchTool" to trigger_action ' + json.dumps(
    json.dumps(original)
)
command = (
    '/usr/bin/pkill -USR1 -u "$(/usr/bin/id -u)" -x PedalGaze || /usr/bin/osascript -e '
    + shlex.quote(fallback)
)
linked = {"BTTPredefinedActionType": 137, "BTTTerminalCommand": command}
a = current()
assert a.get("BTTShortcutToSend") == original["BTTShortcutToSend"] or a.get(
    "BTTTerminalCommand"
) in (command, command.replace("PedalGaze", "GazeTrial"))
config = original if "--restore" in sys.argv else linked


def update(obj):
    btt('update_trigger "' + a["BTTUUID"] + '" json ' + json.dumps(json.dumps(obj)))


if config == linked and a.get("BTTShortcutToSend") == original["BTTShortcutToSend"]:
    update({"BTTShortcutToSend": "-1"})
update(config)
saved = current()
print(saved)
assert all(saved.get(k) == v for k, v in config.items())
