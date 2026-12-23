#!/bin/bash
# A manual layout lasts until the window count changes or the space is revisited.
set -eu
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
state="${TMPDIR:-/tmp}/aerospace-layout-$UID"
mkdir -p -m 700 "$state"
event=${1:-check}
hud="$HOME/.config/aerospace/SpaceHUD.app/Contents/MacOS/spacehud"

show_layout() {
    local ws=${1:-} root=${2:-} app= label
    # A binding and a workspace change can request the same pill. Let the
    # latest event read focus after AeroSpace has finished moving windows.
    echo "$$" > "$state/hud-request"
    sleep 0.06
    [[ $(cat "$state/hud-request") == "$$" ]] || return 0
    if [[ -z $ws ]]; then
        if ! read -r ws root app < <(aerospace list-windows --focused --format '%{workspace} %{workspace-root-container-layout} %{app-name}'); then
            # Empty workspaces have no focused window.
            read -r ws root < <(aerospace list-workspaces --focused --format '%{workspace} %{workspace-root-container-layout}')
        fi
    fi
    label=$ws
    case "$root" in
        *_accordion) label+="  ·  Accordion" ;;
        *_tiles)     label+="  ·  Tiling" ;;
    esac
    if [[ -n $app ]]; then label+="  ·  $app"; fi
    if [[ -x "$hud" ]]; then exec "$hud" "$label"; fi
}

if [[ $event == shortcut ]]; then
    show_layout
    exit 0
fi

# Allow routing rules to finish before counting. Ignore superseded switches.
target=
if [[ $event == switch ]]; then
    target=${AEROSPACE_FOCUSED_WORKSPACE:-}
else
    sleep 0.2
fi
windows=$(aerospace list-windows --all --format '%{workspace} %{window-layout} %{workspace-root-container-layout}')
notice=
for ws in 1-left 2-comms 3-work 4-flex; do
    count=0
    root=
    while read -r name layout mode; do
        [[ $name == "$ws" ]] || continue
        root=$mode
        [[ $layout == floating ]] || count=$((count + 1))
    done <<< "$windows"
    previous=0
    if [[ -f "$state/$ws" ]]; then previous=$(cat "$state/$ws"); fi
    [[ $count != "$previous" || $ws == "$target" ]] || continue
    desired=tiles
    if (( count > 2 )); then desired=accordion; fi
    if [[ -n $root && $root != *_"$desired" ]]; then
        aerospace layout --workspace "$ws" --root "$desired"
        notice=$ws
    fi
    echo "$count" > "$state/$ws"
done

# Read back the actual mode, including for empty spaces and manual overrides.
if [[ -n $target || -n $notice ]]; then
    spaces=$(aerospace list-workspaces --all --format '%{workspace} %{workspace-root-container-layout} %{workspace-is-focused}')
    while read -r ws root focused; do
        if [[ -n $target ]]; then
            [[ $ws == "$target" && $focused == true ]] || continue
        else
            [[ $ws == "$notice" ]] || continue
        fi
        if [[ $focused == true ]]; then
            show_layout
        else
            show_layout "$ws" "$root"
        fi
    done <<< "$spaces"
fi
