#!/usr/bin/env bash
# Measures space-bar caret mode (hold the space bar, slide to move the caret) on a keyboard in a simulator of
# the macOS builder: each row of tool/caret_mode/experiments.tsv is a scripted touch, recorded as a video and
# measured frame by frame (when the keys blank and return, the key colours, where the caret is), plus the
# field's text afterwards. Recordings of an iOS keyboard are the reference the rewritten keyboard is built to.
# Usage: bash tool/measure_caret_mode.sh [simulator name]
#
# Settings (environment variables, all optional):
#   KEYBOARDS    keyboards to measure                                default: "armenian english" (also: rewrite, hayatar)
#   ONLY         measure only experiments whose name starts so       default: every experiment
#   APPEARANCE   light | dark system appearance                      default: light
#   REFERENCE    the iOS keyboard a custom keyboard is compared with default: armenian
#   KEEP_VIDEOS  1 = keep each video.mov beside its tables (under misc/ only)
#   SKIP_BUILD   1 = use the hayatar build already installed
#
# Results, per experiment, frames.tsv (one row per video frame) and steps.tsv (the field's text), and one
# summary.tsv per keyboard, under
#   reference/keyboard/<simulator>-ios<version>/<keyboard>/caret-mode-<appearance>/   for an iOS keyboard (tracked)
#   misc/caret-mode/<simulator>-ios<version>/<keyboard>-<appearance>/                 for Hayatar
set -euo pipefail

simulator_name="${1:-iPhone 18 Pro}"
project_directory="$(cd "$(dirname "$0")/.." && pwd)"

simulator_tools=/mnt/claude-config/skills/ios-simulator/scripts
source "$project_directory/tool/lib/simulator.sh"

[ "${SKIP_BUILD:-0}" = 1 ] || run_app_in_simulator "$project_directory" "$simulator_name"
staged_simulator_tools="$(stage_simulator_tools)"

ssh -o BatchMode=yes builder "bash -s -- $(printf "%q %q %q %q %q %q %q %q" \
  "$simulator_name" "${KEYBOARDS:-armenian english}" "${ONLY:-}" "$project_directory" "${REFERENCE:-armenian}" "$staged_simulator_tools" \
  "${APPEARANCE:-light}" "${KEEP_VIDEOS:-0}")" <<'REMOTE'
set -euo pipefail
simulator_name="$1" keyboards="$2" only="$3" project_directory="$4" reference_keyboard="$5" simulator_tools="$6" appearance="$7" keep_videos="$8"
source "$project_directory/tool/lib/simulator.sh"
tools="$project_directory/tool/caret_mode"

xcrun simctl bootstatus "$simulator_name" -b >/dev/null
ios_version="$(xcrun simctl getenv "$simulator_name" SIMULATOR_RUNTIME_VERSION)"
run_name="$(printf '%s-ios%s' "$simulator_name" "$ios_version" | tr 'A-Z ' 'a-z-')"
console="$(mktemp)"
work_directory="$(mktemp -d)"
recorder=""
trap '[ -z "$recorder" ] || kill -INT "$recorder" 2>/dev/null; stop_app; xcrun simctl ui "$simulator_name" appearance light; rm -rf "$console" "$work_directory" "$simulator_tools"' EXIT
xcrun simctl ui "$simulator_name" appearance "$appearance"
# The build stays off the shared project folder, where the compiler's file renames fail.
swiftc -O "$tools/video_frames.swift" -o "$work_directory/video_frames" 2>"$work_directory/compile.log" || { cat "$work_directory/compile.log" >&2; exit 1; }

launch_state() {
  stop_app
  : > "$console"
  [ "$keyboard_kind" = system ] || rm -f "$drawn_keys_file"
  xcrun simctl launch --console "$simulator_name" "$bundle_identifier" \
    -inputStateCaptureKeyboard "$keyboard_language" -inputStateCaptureOnly "$1" > "$console" 2>&1 < /dev/null &
  local waited=0
  until grep -q $'^CAPTURE\tready\t'"$1"$'\t' "$console"; do
    sleep 1
    waited=$((waited + 1))
    [ "$waited" -lt 40 ] || { echo "$1 never became ready" >&2; exit 1; }
  done
}

drive() {
  local output_directory="$1"
  shift
  perl "$simulator_tools/keyboard_driver.pl" ${driver_options[@]+"${driver_options[@]}"} "$simulator_name" "$output_directory" "$@" < /dev/null
}

for keyboard in $keyboards; do
  select_keyboard "$keyboard"
  driver_options=()
  if [ "$keyboard_kind" = system ]; then
    results_directory="$project_directory/reference/keyboard/$run_name/$keyboard/caret-mode-$appearance"
  else
    results_directory="$project_directory/misc/caret-mode/$run_name/$keyboard-$appearance"
    drawn_keys_file="$(xcrun simctl get_app_container "$simulator_name" "$bundle_identifier" groups | cut -f2 | head -1)/drawn-keys.tsv"
    driver_options=(--drawn-keys "$drawn_keys_file")
  fi
  mkdir -p "$results_directory"

  while IFS=$'\t' read -r experiment state_id kind touches; do
    case "$experiment" in ''|'#'*) continue ;; esac
    case "$experiment" in "$only"*) ;; *) continue ;; esac
    launch_state "$state_id"
    screen_width="$(awk -F'\t' '$1 == "CAPTURE" && $2 == "screen" { print $3; exit }' "$console")"
    observed="$work_directory/observed"
    rm -rf "$observed"
    drive "$observed" observe > /dev/null
    # The driver has no step for a raw touch command; its wait step passes its argument on, so `wait:0 <command>` runs one.
    command="$(perl "$tools/place_touches.pl" "$observed/keys-1.tsv" "$touches")"
    geometry="$(perl "$tools/place_touches.pl" "$([ "$kind" = still ] && echo --every-key || echo --measured-area)" "$observed/keys-1.tsv")"
    experiment_directory="$results_directory/$experiment"
    rm -rf "$experiment_directory"
    mkdir -p "$experiment_directory"
    cp "$observed/keys-1.tsv" "$experiment_directory/keys.tsv"
    if [ "$kind" = still ]; then
      drive "$work_directory/driven" "wait:0 $command" > "$experiment_directory/steps.tsv" &
      driver=$!
      : > "$work_directory/stills.tsv"
      for shot in 1 2 3 4 5 6 7 8 9 10; do
        sleep 0.6
        simulator_screenshot "$simulator_name" "$work_directory/still.png" || continue
        # shellcheck disable=SC2086
        "$work_directory/video_frames" "$work_directory/still.png" "$screen_width" $geometry 2>/dev/null > "$work_directory/still.tsv" || continue
        [ -s "$work_directory/stills.tsv" ] || head -1 "$work_directory/still.tsv" > "$work_directory/stills.tsv"
        awk -F'\t' -v OFS='\t' -v shot="$shot" 'NR == 2 { $1 = shot; print }' "$work_directory/still.tsv" >> "$work_directory/stills.tsv"
      done
      wait "$driver" || echo "$experiment stopped early on $keyboard_name" >&2
      cp "$work_directory/stills.tsv" "$experiment_directory/frames.tsv"
    else
      rm -f "$work_directory/video.mov"
      xcrun simctl io "$simulator_name" recordVideo --codec h264 --force "$work_directory/video.mov" > "$work_directory/recorder.log" 2>&1 &
      recorder=$!
      sleep 2
      drive "$work_directory/driven" "wait:0 $command" > "$experiment_directory/steps.tsv" || echo "$experiment stopped early on $keyboard_name" >&2
      kill -INT "$recorder"
      wait "$recorder" || true
      recorder=""
      # shellcheck disable=SC2086
      "$work_directory/video_frames" "$work_directory/video.mov" "$screen_width" $geometry 2>/dev/null > "$work_directory/frames.tsv"
      cp "$work_directory/frames.tsv" "$experiment_directory/frames.tsv"
      [ "$keep_videos" != 1 ] || [ "$keyboard_kind" = system ] || cp "$work_directory/video.mov" "$experiment_directory/video.mov"
    fi
    printf '%s\t%s\t%s\n' "$keyboard" "$experiment" "$(cut -f4 "$experiment_directory/steps.tsv" | tail -1)"
  done < "$tools/experiments.tsv"

  perl "$tools/summarize_frames.pl" "$tools/experiments.tsv" "$results_directory" > "$work_directory/summary.tsv"
  cp "$work_directory/summary.tsv" "$results_directory/summary.tsv"
  echo "$results_directory/summary.tsv"
  if [ "$keyboard_kind" != system ]; then
    perl "$tools/summarize_frames.pl" --compare "$project_directory/reference/keyboard/$run_name/$reference_keyboard/caret-mode-$appearance/summary.tsv" "$results_directory/summary.tsv"
  fi
done
REMOTE
