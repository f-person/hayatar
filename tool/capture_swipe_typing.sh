#!/usr/bin/env bash
# Films a finger sliding from key to key (swipe typing) on a keyboard in a simulator of the macOS builder and
# keeps every frame as a picture, to see what the keyboard draws along the finger's path and how it fades.
# Usage: bash tool/capture_swipe_typing.sh [simulator name]
#
# Settings (environment variables, all optional):
#   KEYBOARD     english | armenian | hayatar                    default: english
#   WORDS        slides, each as the key it starts on and the key it ends on joined by "-" (the device tools
#                draw one straight stroke per touch)             default: "p-t h-e a-l"
#   SECONDS_PER_WORD  how long each slide lasts                  default: 2
#   APPEARANCE   light | dark                                    default: light
#
# Results: misc/swipe-typing/<keyboard>-<appearance>/<word>/ with video.mov, frames/<n>.jpg (a third of full size),
# frames.tsv (time and colours per frame, as tool/caret_mode/video_frames.swift prints them) and text.txt
# (the field's text afterwards).
set -euo pipefail

simulator_name="${1:-iPhone 18 Pro}"
project_directory="$(cd "$(dirname "$0")/.." && pwd)"
simulator_tools=/mnt/claude-config/skills/ios-simulator/scripts
source "$project_directory/tool/lib/simulator.sh"
staged_simulator_tools="$(stage_simulator_tools)"

ssh -o BatchMode=yes builder "bash -s -- $(printf "%q %q %q %q %q %q %q" "$simulator_name" "${KEYBOARD:-english}" \
  "${WORDS:-p-t h-e a-l}" "${SECONDS_PER_WORD:-2}" "${APPEARANCE:-light}" "$project_directory" "$staged_simulator_tools")" <<'REMOTE'
set -euo pipefail
simulator_name="$1" keyboard="$2" words="$3" seconds="$4" appearance="$5" project_directory="$6" simulator_tools="$7"
source "$project_directory/tool/lib/simulator.sh"
tools="$project_directory/tool/caret_mode"
# A field without automatic capitals, so that the keys carry the lowercase names the words are given in.
state_id=realWorld.tapRecordingField
work="$(mktemp -d)"
console="$work/console"
recorder=""
trap '[ -z "$recorder" ] || kill -INT "$recorder" 2>/dev/null; stop_app; xcrun simctl ui "$simulator_name" appearance light; rm -rf "$work" "$simulator_tools"' EXIT

xcrun simctl bootstatus "$simulator_name" -b >/dev/null
xcrun simctl ui "$simulator_name" appearance "$appearance"
swiftc -O "$tools/video_frames.swift" -o "$work/video_frames"
select_keyboard "$keyboard"
driver_options=()
if [ "$keyboard_kind" != system ]; then
  drawn_keys_file="$(xcrun simctl get_app_container "$simulator_name" "$bundle_identifier" groups | cut -f2 | head -1)/drawn-keys.tsv"
  driver_options=(--drawn-keys "$drawn_keys_file")
fi
results_directory="$project_directory/misc/swipe-typing/$keyboard-$appearance"

for word in $words; do
  stop_app
  : > "$console"
  xcrun simctl launch --console "$simulator_name" "$bundle_identifier" \
    -inputStateCaptureKeyboard "$keyboard_language" -inputStateCaptureOnly "$state_id" > "$console" 2>&1 < /dev/null &
  waited=0
  until grep -q $'^CAPTURE\tready\t'"$state_id"$'\t' "$console"; do
    sleep 1; waited=$((waited + 1))
    [ "$waited" -lt 40 ] || { echo "$state_id never became ready" >&2; exit 1; }
  done
  screen_width="$(awk -F'\t' '$1 == "CAPTURE" && $2 == "screen" { print $3; exit }' "$console")"
  rm -rf "$work/observed" "$work/driven"
  perl "$simulator_tools/keyboard_driver.pl" ${driver_options[@]+"${driver_options[@]}"} "$simulator_name" "$work/observed" observe < /dev/null > /dev/null
  touches="t {$(printf '%s' "$word" | sed 's/-/} f {/g')} $seconds w 2"
  command="$(perl "$tools/place_touches.pl" "$work/observed/keys-1.tsv" "$touches")"
  geometry="$(perl "$tools/place_touches.pl" --measured-area "$work/observed/keys-1.tsv")"
  word_directory="$results_directory/$word"
  rm -rf "$word_directory"
  mkdir -p "$word_directory" "$work/frames"
  rm -f "$work/video.mov" "$work/frames"/*
  xcrun simctl io "$simulator_name" recordVideo --codec h264 --force "$work/video.mov" > "$work/recorder.log" 2>&1 &
  recorder=$!
  sleep 2
  perl "$simulator_tools/keyboard_driver.pl" ${driver_options[@]+"${driver_options[@]}"} "$simulator_name" "$work/driven" "wait:0 $command" < /dev/null \
    | cut -f4 > "$word_directory/text.txt" || echo "$word stopped early" >&2
  kill -INT "$recorder"
  wait "$recorder" || true
  recorder=""
  # shellcheck disable=SC2086
  FRAMES="$work/frames" "$work/video_frames" "$work/video.mov" "$screen_width" $geometry 2>/dev/null > "$word_directory/frames.tsv"
  cp -R "$work/frames" "$word_directory/frames"
  cp "$work/video.mov" "$word_directory/video.mov"
  echo "$keyboard $word: $(ls "$word_directory/frames" | wc -l | tr -d ' ') frames, text: $(cat "$word_directory/text.txt")"
done
REMOTE
