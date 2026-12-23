#!/bin/bash
# Only switch on count changes so Option-A/B can still override the layout.
set -eu
export PATH="/opt/homebrew/bin:/usr/bin:/bin"
state="${TMPDIR:-/tmp}/aerospace-layout-$UID"
mkdir -p -m 700 "$state"
sleep 0.2 # let routing and floating rules finish
windows=$(aerospace list-windows --all --format '%{workspace} %{window-layout} %{workspace-root-container-layout}')
for ws in 1-left 2-comms 3-work 4-flex; do
    count=0
    root=
    while read -r name layout mode; do
        [[ $name == "$ws" && $layout != floating ]] || continue
        count=$((count + 1))
        root=$mode
    done <<< "$windows"
    previous=0
    if [[ -f "$state/$ws" ]]; then previous=$(cat "$state/$ws"); fi
    [[ $count != "$previous" ]] || continue
    if (( count > 2 )); then
        if [[ $root != *_accordion ]]; then
            aerospace layout --workspace "$ws" --root accordion
            touch "$state/$ws.auto"
        fi
    elif [[ -f "$state/$ws.auto" ]]; then
        if [[ $root == *_accordion ]]; then
            aerospace layout --workspace "$ws" --root tiles
        fi
        rm -f "$state/$ws.auto"
    fi
    echo "$count" > "$state/$ws"
done
