#!/usr/bin/env bash
# Measures selecting in space-bar caret mode (hold the space bar, then tap a second finger and the caret's travel
# selects) on a keyboard in a simulator of the macOS builder. Each row of tool/caret_selection/experiments.tsv is
# one scripted two-finger touch, sent by tool/touch_injector; the app reports the field's selection and text at every
# change while it lasts. Recordings of an iOS keyboard are the reference Hayatar is built to.
# Usage: bash tool/measure_caret_selection.sh [simulator name]
#
# Settings (environment variables, all optional):
#   KEYBOARDS    keyboards to measure                             default: "armenian" (also: english, hayatar)
#   ONLY         measure only experiments whose name starts so    default: every experiment
#   SKIP_BUILD   1 = use the hayatar build already installed
#   RESUME       1 = keep the experiments already recorded and measure the rest
#
# Results, per experiment selection.tsv (seconds of system uptime, selection start and length in UTF-16 units, marked
# range, text), start.txt (the uptime at second 0 of the touches), for Hayatar after.png, and one summary.tsv per keyboard, under
#   reference/keyboard/<simulator>-ios<version>/<keyboard>/caret-selection/   for an iOS keyboard (tracked)
#   misc/caret-selection/<simulator>-ios<version>/<keyboard>/                 for Hayatar
set -euo pipefail

simulator_name="${1:-iPhone 18 Pro}"
project_directory="$(cd "$(dirname "$0")/.." && pwd)"

simulator_tools=/mnt/claude-config/skills/ios-simulator/scripts
source "$project_directory/tool/lib/simulator.sh"

[ "${SKIP_BUILD:-0}" = 1 ] || run_app_in_simulator "$project_directory" "$simulator_name"
staged_simulator_tools="$(stage_simulator_tools)"

ssh -o BatchMode=yes builder "bash -s -- $(printf "%q %q %q %q %q %q" \
  "$simulator_name" "${KEYBOARDS:-armenian}" "${ONLY:-}" "$project_directory" "$staged_simulator_tools" "${RESUME:-0}")" <<'REMOTE'
set -euo pipefail
simulator_name="$1" keyboards="$2" only="$3" project_directory="$4" simulator_tools="$5" resume="$6"
source "$project_directory/tool/lib/simulator.sh"
tools="$project_directory/tool/caret_selection"

xcrun simctl bootstatus "$simulator_name" -b >/dev/null
ios_version="$(xcrun simctl getenv "$simulator_name" SIMULATOR_RUNTIME_VERSION)"
# Xcode's interaction tools refuse a name that several simulators share a prefix of; the identifier is exact.
simulator_identifier="$(xcrun simctl getenv "$simulator_name" SIMULATOR_UDID)"
run_name="$(printf '%s-ios%s' "$simulator_name" "$ios_version" | tr 'A-Z ' 'a-z-')"
console="$(mktemp)"
work_directory="$(mktemp -d)"
trap 'stop_app; rm -rf "$console" "$work_directory" "$simulator_tools"' EXIT
# The build stays off the shared project folder, where the compiler's file renames fail.
clang -fobjc-arc -framework Foundation -framework CoreGraphics "$project_directory/tool/touch_injector/touch_injector.m" -o "$work_directory/touch_injector"

for keyboard in $keyboards; do
  select_keyboard "$keyboard"
  driver_options=()
  if [ "$keyboard_kind" = system ]; then
    results_directory="$project_directory/reference/keyboard/$run_name/$keyboard/caret-selection"
  else
    results_directory="$project_directory/misc/caret-selection/$run_name/$keyboard"
    driver_options=(--drawn-keys "$(xcrun simctl get_app_container "$simulator_name" "$bundle_identifier" groups | cut -f2 | head -1)/drawn-keys.tsv")
  fi
  mkdir -p "$results_directory"

  while IFS=$'\t' read -r experiment state_id touches; do
    case "$experiment" in ''|'#'*) continue ;; esac
    case "$experiment" in "$only"*) ;; *) continue ;; esac
    experiment_directory="$results_directory/$experiment"
    [ "$resume" != 1 ] || [ ! -s "$experiment_directory/selection.tsv" ] || continue
    stop_app
    : > "$console"
    xcrun simctl launch --console "$simulator_name" "$bundle_identifier" \
      -inputStateCaptureKeyboard "$keyboard_language" -inputStateCaptureOnly "$state_id" -inputStateCaptureSelectionReport 1 > "$console" 2>&1 < /dev/null &
    waited=0
    until grep -aq $'^CAPTURE\tready\t'"$state_id"$'\t' "$console"; do
      sleep 1
      waited=$((waited + 1))
      [ "$waited" -lt 40 ] || { echo "$state_id never became ready" >&2; exit 1; }
    done
    read -r screen_width screen_height < <(awk -F'\t' '$1 == "CAPTURE" && $2 == "screen" { print $3, $4; exit }' "$console")
    observed="$work_directory/observed"
    rm -rf "$observed"
    perl "$simulator_tools/keyboard_driver.pl" ${driver_options[@]+"${driver_options[@]}"} "$simulator_identifier" "$observed" observe > /dev/null < /dev/null
    placed="$(printf '%s' "$touches" | sed -E 's/\{screen\+([0-9.]+),([0-9.]+)\}/\1 \2/g')"
    placed="$(perl "$tools/../caret_mode/place_touches.pl" "$observed/keys-1.tsv" "$placed" | perl -pe 's/:(-?[\d.]+) (-?[\d.]+)/:$1,$2/g')"
    paths=()
    while IFS= read -r path; do paths+=("$path"); done < <(printf '%s\n' "$placed" | sed 's/ | /\n/g')
    rm -rf "$experiment_directory"
    mkdir -p "$experiment_directory"
    "$work_directory/touch_injector" "$simulator_identifier" "$screen_width" "$screen_height" "${paths[@]}" > "$work_directory/start.txt"
    sleep 1.5
    cp "$work_directory/start.txt" "$experiment_directory/start.txt"
    [ "$keyboard_kind" = system ] || simulator_screenshot "$simulator_name" "$experiment_directory/after.png" || true
    { grep -a $'^CAPTURE\tselection\t' "$console" || true; } | cut -f3- > "$work_directory/selection.tsv"
    cp "$work_directory/selection.tsv" "$experiment_directory/selection.tsv"
    printf '%s\t%s\n' "$keyboard" "$experiment"
  done < "$tools/experiments.tsv"

  perl "$tools/summarize.pl" "$results_directory" > "$work_directory/summary.tsv"
  cp "$work_directory/summary.tsv" "$results_directory/summary.tsv"
  echo "$results_directory/summary.tsv"
done
REMOTE
