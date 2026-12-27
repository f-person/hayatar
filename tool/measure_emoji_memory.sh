#!/usr/bin/env bash
# Measures what the emoji panel costs the keyboard extension in memory, on an iOS simulator of the macOS builder:
# its footprint with the keys alone, with the panel open, and after swiping through every emoji, with the number of
# decoded pictures (CGImage) the process then holds. The simulator's numbers stand in for a phone's; the limit iOS
# sets a keyboard extension is the phone's own.
# Usage: bash tool/measure_emoji_memory.sh [simulator name]
#   SKIP_BUILD   1 = use the hayatar build already installed
set -euo pipefail

simulator_name="${1:-iPhone 18 Pro}"
project_directory="$(cd "$(dirname "$0")/.." && pwd)"
simulator_tools=/mnt/claude-config/skills/ios-simulator/scripts
source "$project_directory/tool/lib/simulator.sh"

[ "${SKIP_BUILD:-0}" = 1 ] || run_app_in_simulator "$project_directory" "$simulator_name"
staged_simulator_tools="$(stage_simulator_tools)"

ssh -o BatchMode=yes builder "bash -s -- $(printf "%q %q %q" "$simulator_name" "$project_directory" "$staged_simulator_tools")" <<'REMOTE'
set -euo pipefail
simulator_name="$1" project_directory="$2" simulator_tools="$3"
source "$project_directory/tool/lib/simulator.sh"
console="$(mktemp)"
work_directory="$(mktemp -d)"
trap 'stop_app; rm -rf "$console" "$work_directory" "$simulator_tools"' EXIT

xcrun simctl bootstatus "$simulator_name" -b >/dev/null
device="$(xcrun simctl list devices available | awk -v name="$simulator_name" 'index($0, "    " name " (") == 1 && match($0, /[0-9A-F-]{36}/) { print substr($0, RSTART, RLENGTH); exit }')"
select_keyboard hayatar
drawn_keys_file="$(xcrun simctl get_app_container "$simulator_name" "$bundle_identifier" groups | cut -f2 | head -1)/drawn-keys.tsv"
stop_app
rm -f "$drawn_keys_file"
# The extension's process outlives the app, with whatever earlier runs left in it.
pkill -f "$device.*HayatarKeyboard.appex" || true
sleep 1
xcrun simctl launch --console "$simulator_name" "$bundle_identifier" \
  -inputStateCaptureKeyboard "$keyboard_language" -inputStateCaptureOnly keyboardType.default -inputStateCaptureEmojiKey on > "$console" 2>&1 < /dev/null &
until grep -q $'^CAPTURE\tready\t' "$console"; do sleep 1; done
sleep 3
process="$(pgrep -f "$device.*HayatarKeyboard.appex" | head -1)"
megabytes() { footprint "$process" | awk '/phys_footprint:/ { print $2; exit }'; }
pictures() { heap "$process" 2>/dev/null | awk '$4 == "CGImage" { print $1 }'; }
report() { printf '%s\t%s MB\t%s pictures\n' "$1" "$(megabytes)" "$(pictures)"; }

report "keys only"
perl "$simulator_tools/keyboard_driver.pl" --drawn-keys "$drawn_keys_file" "$device" "$work_directory" tap:emoji wait:1 < /dev/null > /dev/null
report "panel open"
# Swipes across the middle of the panel's rows on a 402 pt wide phone; eight reach the last flag.
swipes=""
for swipe in 1 2 3 4 5 6 7 8; do swipes="$swipes t 370 650 f 30 650 0.12 w 0.5"; done
for round in 1 2; do
  perl "$project_directory/tool/emoji_keyboard/interact.pl" "$device" "$work_directory" "$swipes" < /dev/null > /dev/null
  report "after $((round * 8)) swipes through the emoji"
done
REMOTE
