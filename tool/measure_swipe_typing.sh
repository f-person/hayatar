#!/usr/bin/env bash
# Records what a keyboard does with scripted slides from key to key (swipe typing) in a simulator of the macOS
# builder: each row of tool/swipe_typing/experiments.tsv is a list of steps played into one field, with the
# field's text read after every step. Recordings of iOS English are what the rewritten keyboard is built to.
# Usage: bash tool/measure_swipe_typing.sh [simulator name]
#
# Settings (environment variables, all optional):
#   KEYBOARD     english | armenian | hayatar                           default: english
#   EXPERIMENTS  the table, from the project folder                     default: tool/swipe_typing/experiments.tsv
#   ONLY         play only experiments whose name starts so             default: every experiment
#   APPEARANCE   light | dark                                           default: light
#   SKIP_BUILD   1 = use the hayatar build already installed
#   SWIPE_TYPING on | off: Hayatar's setting, which then stays so   default: the setting is left as it is
#
# Results: one results.tsv (experiment, step number, step, page, text) under
#   reference/keyboard/<simulator>-ios<version>/<keyboard>/swipe-typing/   for an iOS keyboard (tracked)
#   misc/swipe-typing/<simulator>-ios<version>/<keyboard>/                 for Hayatar
# and pictures under misc/swipe-typing/<simulator>-ios<version>/<keyboard>-<appearance>/<experiment>/: after.png;
# for an experiment of kind `stills` a still-<n>.png every half second while its steps run; for one of kind `video`
# a film of its steps as video.mov and frames.tsv (tool/caret_mode/video_frames.swift's columns; the last is the
# colour inside the band's middle slot, left of its text, where the highlight of a slide shows).
# With ONLY the rows of the experiments played replace their old rows; the other rows stay.
set -euo pipefail

simulator_name="${1:-iPhone 18 Pro}"
project_directory="$(cd "$(dirname "$0")/.." && pwd)"
simulator_tools=/mnt/claude-config/skills/ios-simulator/scripts
source "$project_directory/tool/lib/simulator.sh"

[ "${SKIP_BUILD:-0}" = 1 ] || run_app_in_simulator "$project_directory" "$simulator_name"
staged_simulator_tools="$(stage_simulator_tools)"

ssh -o BatchMode=yes builder "bash -s -- $(printf "%q %q %q %q %q %q %q %q" "$simulator_name" "${KEYBOARD:-english}" \
  "${ONLY:-}" "$project_directory" "$staged_simulator_tools" "${APPEARANCE:-light}" "${EXPERIMENTS:-tool/swipe_typing/experiments.tsv}" "${SWIPE_TYPING:-}")" <<'REMOTE'
set -euo pipefail
simulator_name="$1" keyboard="$2" only="$3" project_directory="$4" simulator_tools="$5" appearance="$6" experiments="$7" swipe_typing="$8"
source "$project_directory/tool/lib/simulator.sh"

xcrun simctl bootstatus "$simulator_name" -b >/dev/null
ios_version="$(xcrun simctl getenv "$simulator_name" SIMULATOR_RUNTIME_VERSION)"
run_name="$(printf '%s-ios%s' "$simulator_name" "$ios_version" | tr 'A-Z ' 'a-z-')"
work="$(mktemp -d)"
console="$work/console"
recorder=""
trap '[ -z "$recorder" ] || kill -INT "$recorder" 2>/dev/null; stop_app; xcrun simctl ui "$simulator_name" appearance light; rm -rf "$work" "$simulator_tools"' EXIT
xcrun simctl ui "$simulator_name" appearance "$appearance"

select_keyboard "$keyboard"
driver_options=()
if [ "$keyboard_kind" = system ]; then
  results_directory="$project_directory/reference/keyboard/$run_name/$keyboard/swipe-typing"
else
  results_directory="$project_directory/misc/swipe-typing/$run_name/$keyboard"
  drawn_keys_file="$(xcrun simctl get_app_container "$simulator_name" "$bundle_identifier" groups | cut -f2 | head -1)/drawn-keys.tsv"
  driver_options=(--drawn-keys "$drawn_keys_file")
fi
pictures_directory="$project_directory/misc/swipe-typing/$run_name/$keyboard-$appearance"
mkdir -p "$results_directory"
: > "$work/results.tsv"

while IFS=$'\t' read -r experiment state_id kind steps; do
  case "$experiment" in ''|'#'*) continue ;; esac
  case "$experiment" in "$only"*) ;; *) continue ;; esac
  stop_app
  : > "$console"
  [ "$keyboard_kind" = system ] || rm -f "$drawn_keys_file"
  xcrun simctl launch --console "$simulator_name" "$bundle_identifier" \
    -inputStateCaptureKeyboard "$keyboard_language" -inputStateCaptureOnly "$state_id" \
    ${swipe_typing:+-inputStateCaptureSwipeTyping "$swipe_typing"} > "$console" 2>&1 < /dev/null &
  waited=0
  until grep -q $'^CAPTURE\tready\t'"$state_id"$'\t' "$console"; do
    sleep 1; waited=$((waited + 1))
    [ "$waited" -lt 40 ] || { echo "$experiment: $state_id never became ready" >&2; exit 1; }
  done
  rm -rf "$work/observed" "$work/driven"
  perl "$simulator_tools/keyboard_driver.pl" ${driver_options[@]+"${driver_options[@]}"} "$simulator_name" "$work/observed" observe < /dev/null > /dev/null
  # A step that names a key in braces is a raw touch command; the driver's wait step passes one on.
  driver_steps=()
  while IFS= read -r step; do
    case "$step" in
      *'{'*) driver_steps+=("wait:0 $(perl "$project_directory/tool/caret_mode/place_touches.pl" "$work/observed/keys-1.tsv" "$step")") ;;
      *) driver_steps+=("$step") ;;
    esac
  done < <(printf '%s\n' "$steps" | sed 's/ | /\
/g')
  experiment_pictures="$pictures_directory/$experiment"
  rm -rf "$experiment_pictures"
  mkdir -p "$experiment_pictures"
  recorder=""
  if [ "$kind" = video ]; then
    [ -x "$work/video_frames" ] || swiftc -O "$project_directory/tool/caret_mode/video_frames.swift" -o "$work/video_frames"
    rm -f "$work/video.mov"
    xcrun simctl io "$simulator_name" recordVideo --codec h264 --force "$work/video.mov" > "$work/recorder.log" 2>&1 &
    recorder=$!
    sleep 2
  fi
  drive() {
    perl "$simulator_tools/keyboard_driver.pl" ${driver_options[@]+"${driver_options[@]}"} "$simulator_name" "$work/driven" "${driver_steps[@]}" < /dev/null \
      > "$work/steps.tsv" || echo "$experiment stopped early on $keyboard_name" >&2
  }
  if [ "$kind" = stills ]; then
    drive &
    driver=$!
    shot=0
    while kill -0 "$driver" 2>/dev/null; do
      shot=$((shot + 1))
      simulator_screenshot "$simulator_name" "$experiment_pictures/still-$(printf '%02d' "$shot").png" || true
      sleep 0.3
    done
    wait "$driver"
  else
    drive
  fi
  if [ -n "$recorder" ]; then
    kill -INT "$recorder"
    wait "$recorder" || true
    recorder=""
    screen_width="$(awk -F'\t' '$1 == "CAPTURE" && $2 == "screen" { print $3; exit }' "$console")"
    geometry="$(perl "$project_directory/tool/caret_mode/place_touches.pl" --measured-area "$work/observed/keys-1.tsv")"
    first_key="$(awk -F'\t' 'length($2) == 1 { print $1; exit }' "$work/observed/keys-1.tsv")"
    middle_slot="$(perl "$project_directory/tool/caret_mode/place_touches.pl" "$work/observed/keys-1.tsv" "{$first_key+122,-52}" | tr ' ' ,)"
    # shellcheck disable=SC2086
    "$work/video_frames" "$work/video.mov" "$screen_width" $geometry "$middle_slot" 2>/dev/null > "$experiment_pictures/frames.tsv"
    cp "$work/video.mov" "$experiment_pictures/video.mov"
  fi
  simulator_screenshot "$simulator_name" "$experiment_pictures/after.png" || true
  # The table keeps each step as the experiment wrote it, key names and all.
  printf '%s\n' "$steps" | sed 's/ | /\
/g' | paste - "$work/steps.tsv" | awk -F'\t' -v OFS='\t' -v experiment="$experiment" '{ print experiment, $2, $1, $4, $5 }' \
    | tee -a "$work/results.tsv"
done < "$project_directory/$experiments"

if [ -n "$only" ] && [ -f "$results_directory/results.tsv" ]; then
  awk -F'\t' 'NR == FNR { played[$1] = 1; next } !($1 in played)' "$work/results.tsv" "$results_directory/results.tsv" > "$work/kept.tsv"
  cat "$work/kept.tsv" "$work/results.tsv" > "$work/merged.tsv"
  cp "$work/merged.tsv" "$results_directory/results.tsv"
else
  cp "$work/results.tsv" "$results_directory/results.tsv"
fi
echo "$results_directory/results.tsv"
REMOTE
