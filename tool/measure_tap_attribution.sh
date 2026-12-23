#!/usr/bin/env bash
# Records which key a keyboard gives a tap to, for taps on keys, in the gaps between them and beside them,
# on a keyboard in a simulator of the macOS builder. The taps are scripted, in batches; the app reports what
# each one typed (tool/tap_attribution/plan_taps.pl has how). The iOS keyboards' tables are what the rewritten
# keyboard is built to.
# Usage: bash tool/measure_tap_attribution.sh [simulator name]
#
# Settings (environment variables, all optional):
#   KEYBOARDS    keyboards to measure       default: "english armenian" (also: hayatar, rewrite)
#   SKIP_BUILD   1 = use the hayatar build already installed
#   LIMIT        stop after this many batches, to try the tool out
#   LIKELY_LETTERS  on | off: Hayatar's setting that favours likely letters; results then go to a folder
#                named <keyboard>-likely-letters-<on|off>     default: the setting is left as it is
#
# Results, per keyboard, keys.tsv (the keys on screen), taps.tsv (x, y, result; see tap_attribution/read_taps.pl)
# and reports.tsv (the app's lines), under
#   reference/keyboard/<simulator>-ios<version>/<keyboard>/tap-attribution/   for an iOS keyboard (tracked)
#   misc/tap-attribution/<simulator>-ios<version>/<keyboard>/                 for Hayatar
set -euo pipefail

simulator_name="${1:-iPhone 18 Pro}"
project_directory="$(cd "$(dirname "$0")/.." && pwd)"
simulator_tools=/mnt/claude-config/skills/ios-simulator/scripts
source "$project_directory/tool/lib/simulator.sh"

[ "${SKIP_BUILD:-0}" = 1 ] || run_app_in_simulator "$project_directory" "$simulator_name"
staged_simulator_tools="$(stage_simulator_tools)"

ssh -o BatchMode=yes builder "bash -s -- $(printf "%q %q %q %q %q %q" \
  "$simulator_name" "${KEYBOARDS:-english armenian}" "$project_directory" "$staged_simulator_tools" "${LIMIT:-0}" "${LIKELY_LETTERS:-}")" <<'REMOTE'
set -euo pipefail
simulator_name="$1" keyboards="$2" project_directory="$3" simulator_tools="$4" limit="$5" likely_letters="$6"
source "$project_directory/tool/lib/simulator.sh"
tools="$project_directory/tool/tap_attribution"
state_id=realWorld.tapRecordingField

xcrun simctl bootstatus "$simulator_name" -b >/dev/null
ios_version="$(xcrun simctl getenv "$simulator_name" SIMULATOR_RUNTIME_VERSION)"
run_name="$(printf '%s-ios%s' "$simulator_name" "$ios_version" | tr 'A-Z ' 'a-z-')"
console="$(mktemp)"
work="$(mktemp -d)"
trap 'stop_app; rm -rf "$console" "$work" "$simulator_tools"' EXIT

for keyboard in $keyboards; do
  select_keyboard "$keyboard"
  driver_options=()
  if [ "$keyboard_kind" = system ]; then
    results_directory="$project_directory/reference/keyboard/$run_name/$keyboard/tap-attribution"
  else
    results_directory="$project_directory/misc/tap-attribution/$run_name/$keyboard${likely_letters:+-likely-letters-$likely_letters}"
    drawn_keys_file="$(xcrun simctl get_app_container "$simulator_name" "$bundle_identifier" groups | cut -f2 | head -1)/drawn-keys.tsv"
    driver_options=(--drawn-keys "$drawn_keys_file")
    rm -f "$drawn_keys_file"
  fi
  # A launch right after another run sometimes never shows the field; a second try does.
  for attempt in 1 2 3; do
    stop_app
    : > "$console"
    xcrun simctl launch --console "$simulator_name" "$bundle_identifier" \
      -inputStateCaptureKeyboard "$keyboard_language" -inputStateCaptureOnly "$state_id" -inputStateCaptureTypingReport 1 \
      ${likely_letters:+-inputStateCaptureLikelyLetters "$likely_letters"} > "$console" 2>&1 < /dev/null &
    waited=0
    until grep -q $'^CAPTURE\tready\t'"$state_id"$'\t' "$console" || [ "$waited" -ge 30 ]; do
      sleep 1; waited=$((waited + 1))
    done
    [ "$waited" -ge 30 ] || break
    [ "$attempt" -lt 3 ] || { echo "$state_id never became ready on $keyboard_name" >&2; exit 1; }
  done
  screen_width="$(awk -F'\t' '$1 == "CAPTURE" && $2 == "screen" { print $3 }' "$console")"
  rm -rf "$work/observed" "$work/steps"
  perl "$simulator_tools/keyboard_driver.pl" ${driver_options[@]+"${driver_options[@]}"} "$simulator_name" "$work/observed" observe < /dev/null > /dev/null
  steps=()
  while IFS= read -r step; do steps+=("$step"); done < <(perl "$tools/plan_taps.pl" "$work/observed/keys-1.tsv" "$screen_width" "$work/probes.tsv")
  [ "$limit" = 0 ] || steps=("${steps[@]:0:$limit}")
  echo "$keyboard_name: ${#steps[@]} batches" >&2
  mkdir -p "$results_directory"
  cp "$work/observed/keys-1.tsv" "$results_directory/keys.tsv"
  perl "$simulator_tools/keyboard_driver.pl" ${driver_options[@]+"${driver_options[@]}"} "$simulator_name" "$work/steps" "${steps[@]}" < /dev/null \
    > /dev/null || echo "$keyboard_name stopped early" >&2
  sleep 1
  grep $'^CAPTURE\ttyped\t' "$console" > "$results_directory/reports.tsv" || true
  perl "$tools/read_taps.pl" "$work/probes.tsv" < "$results_directory/reports.tsv" > "$results_directory/taps.tsv"
  rm -f "$results_directory/steps.tsv"
  awk -F'\t' 'NR > 1 { split($3, kind, ":"); count[kind[1] == "unclear" ? "unclear" : (length($3) > 2 ? $3 : "character")]++ }
    END { for (result in count) printf "%s %d  ", result, count[result]; print "" }' "$results_directory/taps.tsv" | sed "s/^/$keyboard_name: /" >&2
done
REMOTE
