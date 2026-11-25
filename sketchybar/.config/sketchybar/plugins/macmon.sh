#!/bin/sh
# One shared two-second macmon sample; scaled ratios match macmon's current UI mode.
MACMON_BIN=${MACMON_BIN:-/opt/homebrew/bin/macmon}
SKETCHYBAR_BIN=${SKETCHYBAR_BIN:-/opt/homebrew/bin/sketchybar}

sample=$("$MACMON_BIN" pipe -s 1 -i 2000 2>/dev/null) || sample=''
values=$(printf '%s\n' "$sample" | /usr/bin/jq -er '
  [.cpu_scaled_ratio, .gpu_scaled_ratio] |
  if all(.[]; type == "number" and . >= 0 and . <= 1)
  then @tsv else error("invalid macmon ratios") end' 2>/dev/null) || values=''
if [ -z "$values" ]; then
  "$SKETCHYBAR_BIN" --set cpu label="--" --set gpu label="--"
  exit 0
fi
cpu=$(printf '%s\n' "$values" | /usr/bin/awk '{print $1}')
gpu=$(printf '%s\n' "$values" | /usr/bin/awk '{print $2}')
cpu_label=$( /usr/bin/awk -v n="$cpu" 'BEGIN {printf "%d%%", n*100+0.5}')
gpu_label=$( /usr/bin/awk -v n="$gpu" 'BEGIN {printf "%d%%", n*100+0.5}')
"$SKETCHYBAR_BIN" --set cpu icon="󰻠" label="$cpu_label" --push cpu "$cpu" \
  --set gpu icon="󰢮" label="$gpu_label" --push gpu "$gpu"
