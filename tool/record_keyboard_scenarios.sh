#!/usr/bin/env bash
# Plays the typing scenarios of tool/keyboard_scenarios.tsv on a keyboard in a simulator of the macOS
# builder and records what it did: the field's text and the page after every step, and every key's
# rectangle. Recordings of an iOS keyboard are the reference; a recording of Hayatar is compared with it.
# Usage: bash tool/record_keyboard_scenarios.sh [simulator name]
#
# Settings (environment variables, all optional):
#   KEYBOARD     english | armenian | hayatar                                default: armenian
#   SCENARIOS    the scenario table, from the project folder         default: tool/keyboard_scenarios.tsv
#                (tool/hayatar_scenarios.tsv: what only Hayatar has; compare with REFERENCE=hayatar-only)
#   REFERENCE    the iOS keyboard Hayatar is compared with           default: armenian
#   ONLY         record only scenarios whose name starts so         default: every scenario
#   SKIP_BUILD   1 = use the hayatar build already installed
# Hayatar is run with its default dictionary (Hayatar (mix)), whichever one the simulator has saved.
#
# Besides the driver's steps a scenario may hold slide:<key>-<key>, a straight stroke of half a second from the
# middle of one key to the middle of another (swipe typing).
#
# Results, per scenario, steps.tsv and keys-<step>.tsv under
#   reference/keyboard/<simulator>-ios<version>/<keyboard>/        for an iOS keyboard (tracked)
#   misc/keyboard-scenarios/<simulator>-ios<version>/<keyboard>/  for Hayatar
set -euo pipefail

simulator_name="${1:-iPhone 18 Pro}"
project_directory="$(cd "$(dirname "$0")/.." && pwd)"

simulator_tools=/mnt/claude-config/skills/ios-simulator/scripts
source "$project_directory/tool/lib/simulator.sh"

[ "${SKIP_BUILD:-0}" = 1 ] || run_app_in_simulator "$project_directory" "$simulator_name"
staged_simulator_tools="$(stage_simulator_tools)"

ssh -o BatchMode=yes builder "bash -s -- $(printf "%q %q %q %q %q %q %q" \
  "$simulator_name" "${KEYBOARD:-armenian}" "${ONLY:-}" "$project_directory" "${REFERENCE:-armenian}" "$staged_simulator_tools" \
  "${SCENARIOS:-tool/keyboard_scenarios.tsv}")" <<'REMOTE'
set -euo pipefail
simulator_name="$1" keyboard="$2" only="$3" project_directory="$4" reference_keyboard="$5" simulator_tools="$6" scenarios="$7"
source "$project_directory/tool/lib/simulator.sh"

xcrun simctl bootstatus "$simulator_name" -b >/dev/null
ios_version="$(xcrun simctl getenv "$simulator_name" SIMULATOR_RUNTIME_VERSION)"
run_name="$(printf '%s-ios%s' "$simulator_name" "$ios_version" | tr 'A-Z ' 'a-z-')"
console="$(mktemp)"
trap 'stop_app; rm -rf "$console" "$console.steps" "$simulator_tools"' EXIT
slide_seconds=0.5

select_keyboard "$keyboard"
reference_directory="$project_directory/reference/keyboard/$run_name/$reference_keyboard"
driver_options=()
if [ "$keyboard_kind" = system ]; then
  results_directory="$project_directory/reference/keyboard/$run_name/$keyboard"
else
  results_directory="$project_directory/misc/keyboard-scenarios/$run_name/$keyboard"
  drawn_keys_file="$(xcrun simctl get_app_container "$simulator_name" "$bundle_identifier" groups | cut -f2 | head -1)/drawn-keys.tsv"
  driver_options=(--drawn-keys "$drawn_keys_file")
fi
differing_scenarios=0

while IFS=$'\t' read -r scenario state_id steps; do
  case "$scenario" in ''|'#'*) continue ;; esac
  case "$scenario" in "$only"*) ;; *) continue ;; esac
  stop_app
  : > "$console"
  [ "$keyboard_kind" = system ] || rm -f "$drawn_keys_file"
  xcrun simctl launch --console "$simulator_name" "$bundle_identifier" \
    -inputStateCaptureKeyboard "$keyboard_language" -inputStateCaptureOnly "$state_id" \
    -inputStateCaptureDictionary hayatarReformed > "$console" 2>&1 < /dev/null &
  waited=0
  until grep -q $'^CAPTURE\tready\t'"$state_id"$'\t' "$console"; do
    sleep 1
    waited=$((waited + 1))
    [ "$waited" -lt 40 ] || { echo "$scenario: $state_id never became ready" >&2; exit 1; }
  done
  # A keyboard extension starting for the first time since the simulator booted writes its keys a little late.
  if [ "$keyboard_kind" != system ]; then
    waited=0
    until [ -s "$drawn_keys_file" ] || [ "$waited" -ge 20 ]; do sleep 0.5; waited=$((waited + 1)); done
  fi
  scenario_directory="$results_directory/$scenario"
  rm -rf "$scenario_directory"
  mkdir -p "$scenario_directory"
  # A slide is drawn by a raw touch command, which the driver's wait step passes on; the table keeps the step's name.
  driver_steps=()
  for step in $steps; do
    case "$step" in
      slide:*)
        [ -f "$scenario_directory/observed/keys-1.tsv" ] || perl "$simulator_tools/keyboard_driver.pl" ${driver_options[@]+"${driver_options[@]}"} \
          "$simulator_name" "$scenario_directory/observed" observe < /dev/null > /dev/null
        slide="${step#slide:}"
        driver_steps+=("wait:0 $(perl "$project_directory/tool/caret_mode/place_touches.pl" "$scenario_directory/observed/keys-1.tsv" \
          "t {${slide%%-*}} f {${slide#*-}} $slide_seconds")") ;;
      *) driver_steps+=("$step") ;;
    esac
  done
  rm -rf "$scenario_directory/observed"
  printf '%s\n' $steps > "$console.steps"
  if ! perl "$simulator_tools/keyboard_driver.pl" ${driver_options[@]+"${driver_options[@]}"} "$simulator_name" "$scenario_directory" "${driver_steps[@]}" < /dev/null \
    | awk -F'\t' -v OFS='\t' -v names="$console.steps" 'BEGIN { while ((getline name < names) > 0) step[++count] = name } { $2 = step[$1]; print; fflush() }' \
    | tee "$scenario_directory/steps.tsv" | sed "s/^/$scenario	/"; then
    echo "$scenario stopped early on $keyboard_name" >&2
    [ "$keyboard_kind" != system ] || exit 1
  fi
  if [ "$keyboard_kind" != system ] && ! diff -q "$reference_directory/$scenario/steps.tsv" "$scenario_directory/steps.tsv" >/dev/null; then
    differing_scenarios=$((differing_scenarios + 1))
    echo "$scenario differs from $reference_keyboard:"
    diff "$reference_directory/$scenario/steps.tsv" "$scenario_directory/steps.tsv" | sed 's/^/  /' || true
  fi
done < "$project_directory/$scenarios"
[ "$keyboard_kind" = system ] || echo "$differing_scenarios scenarios differ from $reference_keyboard"
REMOTE
