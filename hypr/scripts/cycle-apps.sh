#!/usr/bin/env bash
# Cycle focus between all open windows across all workspaces (skipping empty ones).
set -euo pipefail

direction="${1:-next}"

active=$(hyprctl activewindow -j | jq -r '.address // empty')
mapfile -t windows < <(hyprctl clients -j | jq -r 'sort_by(.focusHistoryID) | .[].address')

count=${#windows[@]}
if (( count <= 1 )); then
    exit 0
fi

idx=0
for i in "${!windows[@]}"; do
    if [[ "${windows[$i]}" == "$active" ]]; then
        idx=$i
        break
    fi
done

if [[ "$direction" == "prev" ]]; then
    target_idx=$(( (idx - 1 + count) % count ))
else
    target_idx=$(( (idx + 1) % count ))
fi

hyprctl dispatch focuswindow "address:${windows[$target_idx]}" >/dev/null
