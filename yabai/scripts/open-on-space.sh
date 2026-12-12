#!/usr/bin/env sh
#
# Generic "open <app> and put its window on <space>" helper.
#
# Used for apps that should live on a fixed desktop regardless of where
# they're launched from (currently Discord -> Desktop 4). Cold launches
# get placed by the yabai rule at window-creation time; this script
# additionally forces the window to the target space for warm launches
# (app already running), where the rule never fires.
#
# Usage: open-on-space.sh "AppName" <space>
#
set -eu

app_name="${1:?usage: open-on-space.sh \"AppName\" <space>}"
space="${2:?usage: open-on-space.sh \"AppName\" <space>}"

open -a "$app_name"

# Poll for a window of the app (new or existing), up to ~5s.
window_id=""
i=0
while [ "$i" -lt 25 ]; do
    window_id=$(yabai -m query --windows 2>/dev/null | jq -r --arg app "$app_name" '[.[] | select(.app == $app)] | last | .id // empty')
    [ -n "$window_id" ] && break
    sleep 0.2
    i=$((i + 1))
done

[ -n "$window_id" ] || exit 0

current_space=$(yabai -m query --windows --window "$window_id" 2>/dev/null | jq -r '.space // empty')
if [ "$current_space" != "$space" ]; then
    yabai -m window "$window_id" --space "$space" || true
    # Poll-confirm the move before focusing, like route-zoom-to-space.sh
    i=0
    while [ "$i" -lt 10 ]; do
        now=$(yabai -m query --windows --window "$window_id" 2>/dev/null | jq -r '.space // empty')
        [ "$now" = "$space" ] && break
        sleep 0.3
        i=$((i + 1))
    done
fi

# `space --focus` exits non-zero (harmlessly) when already focused.
yabai -m space --focus "$space" || true
# `space --focus`, `window --focus` are asynchronous — give the focus
# settle before the window focus, like route-zoom-to-space.sh.
sleep 0.5
i=0
while [ "$i" -lt 10 ]; do
    focused=$(yabai -m query --windows --window "$window_id" 2>/dev/null | jq -r '.["has-focus"] // empty')
    [ "$focused" = "true" ] && exit 0
    yabai -m window --focus "$window_id" || true
    sleep 0.3
    i=$((i + 1))
done
