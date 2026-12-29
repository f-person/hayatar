#!/usr/bin/env bash
# Screenshots every catalogued input state of the Input States screen, once per keyboard, on an iOS
# simulator of the macOS builder, then builds the comparison page.
# Usage: bash tool/capture_input_states.sh [simulator name]
#
# Settings (environment variables, all optional):
#   KEYBOARDS    keyboards to capture, in page order       default: "english armenian hayatar"
#   ONLY         recapture only states whose id starts so  default: every state (e.g. ONLY=keyboardType.)
#   APPEARANCE   light | dark system appearance            default: light
#   ORIENTATION  portrait | landscape                      default: portrait
#   BACKDROP     RRGGBB colour to fill the screen behind the keyboard with, or bars for eight colours   default: none
#   THEME        standard | brown | darkRed | teal | pink | carrot | red | orange | yellow | green | blue | violet keyboard theme                default: standard
#   SKIP_BUILD   1 = use the hayatar build already installed
#
# english and armenian are the built-in iOS keyboards, hayatar is this app's; the script enables any that is
# missing from the simulator's keyboard list.
# Results: misc/input-states/<simulator>[-<theme>]-<appearance>/ (PNG per state and keyboard, index.html, and for the
# iOS keyboards a table of every key's touch area per state)
set -euo pipefail

simulator_name="${1:-iPhone 18 Pro}"
keyboards="${KEYBOARDS:-english armenian hayatar}"
appearance="${APPEARANCE:-light}"
project_directory="$(cd "$(dirname "$0")/.." && pwd)"
orientation="${ORIENTATION:-portrait}"
run_name="$(printf '%s' "$simulator_name" | tr 'A-Z ' 'a-z-' | tr -d '()')"
[ "$orientation" = portrait ] || run_name="$run_name-$orientation"
backdrop="${BACKDROP:-}"
[ -z "$backdrop" ] || run_name="$run_name-backdrop$backdrop"
theme="${THEME:-standard}"
case "$theme" in standard | brown | darkRed | teal | pink | carrot | red | orange | yellow | green | blue | violet) ;; *) echo "unknown THEME: $theme" >&2; exit 1 ;; esac
[ "$theme" = standard ] || run_name="$run_name-$theme"
run_name="$run_name-$appearance"
results_directory="$project_directory/misc/input-states/$run_name"

simulator_tools=/mnt/claude-config/skills/ios-simulator/scripts
source "$project_directory/tool/lib/simulator.sh"

[ "${SKIP_BUILD:-0}" = 1 ] || run_app_in_simulator "$project_directory" "$simulator_name"
staged_simulator_tools="$(stage_simulator_tools)"

ssh -o BatchMode=yes builder "bash -s -- $(printf "%q %q %q %q %q %q %q %q %q %q" \
  "$simulator_name" "$keyboards" "$appearance" "${ONLY:-}" "$results_directory" "$project_directory" "$staged_simulator_tools" "$orientation" "$backdrop" "$theme")" <<'REMOTE'
set -euo pipefail
simulator_name="$1" keyboards="$2" appearance="$3" only="$4" results_directory="$5" project_directory="$6" simulator_tools="$7" orientation="$8" backdrop="$9" theme="${10}"
trap 'rm -rf "$simulator_tools"' EXIT
source "$project_directory/tool/lib/simulator.sh"
advance_notification="$bundle_identifier.inputStateCapture.advance"

xcrun simctl bootstatus "$simulator_name" -b >/dev/null
xcrun simctl ui "$simulator_name" appearance "$appearance"
mkdir -p "$results_directory"
xcrun simctl getenv "$simulator_name" SIMULATOR_RUNTIME_VERSION > "$results_directory/ios-version.txt"

# Puts a row into a tab-separated table: in place of the row with the same first column, or at the end.
replace_row() {
  local table="$1" key="$2" row="$3"
  touch "$table"
  awk -F'\t' -v key="$key" -v row="$row" '$1 == key { print row; found = 1; next } { print } END { if (!found) print row }' "$table" > "$table.new"
  mv "$table.new" "$table"
}

# Saves the table of the keys on screen; Xcode's interaction tool times out now and then, so it gets a second try.
record_keys() {
  local table="$1" folder attempt
  folder="$(mktemp -d)"
  rm -f "$table"
  for attempt in 1 2; do
    if perl "$simulator_tools/keyboard_driver.pl" "$simulator_name" "$folder" observe >/dev/null 2>&1 < /dev/null; then
      cp "$folder/keys-1.tsv" "$table"
      break
    fi
  done
  rm -rf "$folder"
  [ -f "$table" ] || echo "no key table for $table" >&2
}

capture_events() {
  local line event subject
  while IFS= read -r -t 90 line; do
    case "$line" in CAPTURE$'\t'*) ;; *) continue ;; esac
    IFS=$'\t' read -r _ event subject _ <<<"$line"
    case "$event" in
      screen) printf '%s\n' "${line#CAPTURE$'\t'screen$'\t'}" > "$results_directory/screen.tsv" ;;
      state) printf '%s\n' "${line#CAPTURE$'\t'state$'\t'}" >> "$results_directory/states.tsv.new" ;;
      ready)
        simulator_screenshot "$simulator_name" "$screenshots_directory/$subject.png" || return 1
        [ "$keyboard_kind" != system ] || record_keys "$screenshots_directory/$subject.keys.tsv"
        replace_row "$results_directory/$keyboard.tsv" "$subject" "${line#CAPTURE$'\t'ready$'\t'}"
        echo "$keyboard $subject"
        xcrun simctl spawn "$simulator_name" notifyutil -p "$advance_notification"
        ;;
      finished) return 0 ;;
      error) echo "$keyboard: $subject" >&2; return 1 ;;
    esac
  done
  echo "$keyboard: the app went silent" >&2
  return 1
}

for keyboard in $keyboards; do
  screenshots_directory="$results_directory/$keyboard"
  mkdir -p "$screenshots_directory"
  : > "$results_directory/states.tsv.new"
  stop_app
  select_keyboard "$keyboard"
  replace_row "$results_directory/keyboards.tsv" "$keyboard" "$keyboard"$'\t'"$keyboard_name"$'\t'"$keyboard_kind"
  launch_arguments=(-inputStateCaptureKeyboard "$keyboard_language")
  [ -z "$only" ] || launch_arguments+=(-inputStateCaptureOnly "$only")
  [ "$orientation" = portrait ] || launch_arguments+=(-inputStateCaptureOrientation "$orientation")
  [ -z "$backdrop" ] || launch_arguments+=(-inputStateCaptureBackdrop "$backdrop")
  launch_arguments+=(-inputStateCaptureTheme "$theme")

  xcrun simctl launch --console "$simulator_name" "$bundle_identifier" "${launch_arguments[@]}" 2>&1 |
  {
    capture_events || { stop_app; exit 1; }
    stop_app
  }
  mv "$results_directory/states.tsv.new" "$results_directory/states.tsv"
done

bash "$project_directory/tool/input_states_page.sh" "$results_directory"
REMOTE
