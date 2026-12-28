#!/usr/bin/env bash
# Opens and closes the keyboard many times on an iOS simulator of the macOS builder and measures what each opening
# leaves behind in the extension's process: its footprint, and how many of its key views are still alive. iOS makes a
# new view controller at every opening and keeps the process, and ends a keyboard that passes its memory limit (about
# 77 MB on the iPhones reported), showing its own keyboard in its place.
# Fails when an opening leaves more than LIMIT_KB behind or more than one key view stays alive.
# Usage: bash tool/measure_open_close_memory.sh [simulator name]
#   ROUNDS       times through the autocapitalization states         default: 10
#   LIMIT_KB     most an opening may leave behind, in KB             default: 100
#   SKIP_BUILD   1 = use the hayatar build already installed
set -euo pipefail

simulator_name="${1:-iPhone 18 Pro}"
rounds="${ROUNDS:-10}"
limit_kilobytes="${LIMIT_KB:-100}"
project_directory="$(cd "$(dirname "$0")/.." && pwd)"
simulator_tools=/mnt/claude-config/skills/ios-simulator/scripts
source "$project_directory/tool/lib/simulator.sh"

[ "${SKIP_BUILD:-0}" = 1 ] || run_app_in_simulator "$project_directory" "$simulator_name"
staged_simulator_tools="$(stage_simulator_tools)"

ssh -o BatchMode=yes builder "bash -s -- $(printf "%q %q %q %q %q" "$simulator_name" "$project_directory" "$rounds" "$limit_kilobytes" "$staged_simulator_tools")" <<'REMOTE'
set -euo pipefail
simulator_name="$1" project_directory="$2" rounds="$3" limit_kilobytes="$4" simulator_tools="$5"
source "$project_directory/tool/lib/simulator.sh"
console="$(mktemp)"
trap 'stop_app; rm -rf "$console" "$simulator_tools"' EXIT

xcrun simctl bootstatus "$simulator_name" -b >/dev/null
device="$(xcrun simctl list devices available | awk -v name="$simulator_name" 'index($0, "    " name " (") == 1 && match($0, /[0-9A-F-]{36}/) { print substr($0, RSTART, RLENGTH); exit }')"
select_keyboard hayatar
stop_app
# The extension's process outlives the app, with whatever earlier runs left in it.
pkill -9 -f "$device.*HayatarKeyboard.appex" || true
sleep 1

extension_process() { pgrep -f "$device.*HayatarKeyboard.appex/HayatarKeyboard" | head -1; }
kilobytes() { footprint --format bytes "$1" | awk '/phys_footprint:/ { printf "%.0f", $2 / 1024; exit }'; }
key_views() { heap "$1" 2>/dev/null | awk '$4 == "KeyboardView" { print $1; found = 1 } END { if (!found) print 0 }'; }
openings() { grep -c $'^CAPTURE\tready\t' "$console" || true; }

launch() {
  : > "$console"
  xcrun simctl launch --console "$simulator_name" "$bundle_identifier" \
    -inputStateCaptureKeyboard "$keyboard_language" -inputStateCaptureOnly autocapitalization. -inputStateCaptureHurriedRounds "$1" > "$console" 2>&1 < /dev/null &
}
wait_until_finished() {
  local waited=0
  until grep -q $'^CAPTURE\tfinished' "$console"; do
    sleep 1
    waited=$((waited + 1))
    if grep -q $'^CAPTURE\terror' "$console" || [ "$waited" -gt $(( $1 * 60 + 60 )) ]; then
      echo "the app stopped after $(openings) openings: $(grep $'^CAPTURE\terror' "$console" || echo 'it went silent')" >&2
      exit 1
    fi
  done
}

# One round first, so that what a process reads once (the dictionary, the key pictures) is not counted as left behind.
launch 1
wait_until_finished 1
process="$(extension_process)"
[ -n "$process" ] || { echo "the keyboard extension is not running: iOS showed another keyboard" >&2; exit 1; }
first_kilobytes="$(kilobytes "$process")"
stop_app

launch "$rounds"
wait_until_finished "$rounds"
measured_openings="$(openings)"
[ "$(extension_process)" = "$process" ] || { echo "the keyboard extension was restarted during the run: it crashed or was ended" >&2; exit 1; }
last_kilobytes="$(kilobytes "$process")"
alive_key_views="$(key_views "$process")"

left_behind="$(awk -v first="$first_kilobytes" -v last="$last_kilobytes" -v count="$measured_openings" 'BEGIN { printf "%.0f", (last - first) / count }')"
printf 'openings\t%s\n' "$measured_openings"
printf 'footprint after the first round\t%.1f MB\n' "$(awk -v k="$first_kilobytes" 'BEGIN { print k / 1024 }')"
printf 'footprint at the end\t%.1f MB\n' "$(awk -v k="$last_kilobytes" 'BEGIN { print k / 1024 }')"
printf 'left behind per opening\t%s KB (limit %s)\n' "$left_behind" "$limit_kilobytes"
printf 'key views alive\t%s (limit 1)\n' "$alive_key_views"
[ "$left_behind" -le "$limit_kilobytes" ] && [ "$alive_key_views" -le 1 ]
REMOTE
