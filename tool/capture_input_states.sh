#!/usr/bin/env bash
# Screenshots every catalogued input state of the Input States screen, once per keyboard, on an iOS
# simulator of the macOS builder, then builds the comparison page.
# Usage: bash tool/capture_input_states.sh [simulator name]
#
# Settings (environment variables, all optional):
#   KEYBOARDS    keyboards to capture, in page order       default: "english armenian hayatar"
#   ONLY         recapture only states whose id starts so  default: every state (e.g. ONLY=keyboardType.)
#   APPEARANCE   light | dark system appearance            default: light
#   SKIP_BUILD   1 = use the hayatar build already installed
#
# english and armenian are the built-in iOS keyboards, hayatar is this app's; the script enables any that is
# missing from the simulator's keyboard list.
# Results: misc/input-states/<simulator>-<appearance>/ (PNG per state and keyboard, index.html)
set -euo pipefail

simulator_name="${1:-iPhone 18 Pro}"
keyboards="${KEYBOARDS:-english armenian hayatar}"
appearance="${APPEARANCE:-light}"
project_directory="$(cd "$(dirname "$0")/.." && pwd)"
run_name="$(printf '%s-%s' "$simulator_name" "$appearance" | tr 'A-Z ' 'a-z-')"
results_directory="$project_directory/misc/input-states/$run_name"

[ "${SKIP_BUILD:-0}" = 1 ] || bash "$project_directory/tool/run_ios_simulator.sh" "$simulator_name"

ssh -o BatchMode=yes builder "bash -s -- $(printf "%q %q %q %q %q %q" \
  "$simulator_name" "$keyboards" "$appearance" "${ONLY:-}" "$results_directory" "$project_directory")" <<'REMOTE'
set -euo pipefail
simulator_name="$1" keyboards="$2" appearance="$3" only="$4" results_directory="$5" project_directory="$6"
bundle_identifier=dev.fperson.hayatar
advance_notification="$bundle_identifier.inputStateCapture.advance"

xcrun simctl bootstatus "$simulator_name" -b >/dev/null
# The simulator cannot write into the shared project folder, so screenshots land here first.
screenshot_file="$(mktemp -d)/screenshot.png"
trap 'rm -rf "$(dirname "$screenshot_file")"' EXIT
stop_app() { xcrun simctl terminate "$simulator_name" "$bundle_identifier" >/dev/null 2>&1 || true; }
xcrun simctl ui "$simulator_name" appearance "$appearance"
mkdir -p "$results_directory"

# A field can only name a language; iOS then opens the keyboard it last used for that language.
# Sets keyboard_name, keyboard_kind (system: drawn by iOS, custom: an extension) and keyboard_language (the
# app's launch argument), and makes the keyboard that choice.
select_keyboard() {
  local identifier language_key
  case "$1" in
    english) keyboard_name="iOS English" keyboard_kind=system keyboard_language=english language_key=en_US identifier="en_US@sw=QWERTY;hw=Automatic" ;;
    armenian) keyboard_name="iOS Armenian" keyboard_kind=system keyboard_language=armenian language_key=hy identifier="hy@sw=Armenian;hw=Automatic" ;;
    hayatar) keyboard_name="Hayatar" keyboard_kind=custom keyboard_language=armenian language_key=hy identifier="$bundle_identifier.Armenian" ;;
    *) echo "unknown keyboard: $1" >&2; return 1 ;;
  esac
  xcrun simctl spawn "$simulator_name" defaults read .GlobalPreferences AppleKeyboards | grep -qF "\"$identifier\"" \
    || xcrun simctl spawn "$simulator_name" defaults write .GlobalPreferences AppleKeyboards -array-add "$identifier"
  xcrun simctl spawn "$simulator_name" defaults write com.apple.keyboard.preferences KeyboardLastUsedForLanguage -dict-add "$language_key" "$identifier"
}

# Puts a row into a tab-separated table: in place of the row with the same first column, or at the end.
replace_row() {
  local table="$1" key="$2" row="$3"
  touch "$table"
  awk -F'\t' -v key="$key" -v row="$row" '$1 == key { print row; found = 1; next } { print } END { if (!found) print row }' "$table" > "$table.new"
  mv "$table.new" "$table"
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
        xcrun simctl io "$simulator_name" screenshot "$screenshot_file" >/dev/null 2>&1 || return 1
        cp "$screenshot_file" "$screenshots_directory/$subject.png"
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

  xcrun simctl launch --console "$simulator_name" "$bundle_identifier" "${launch_arguments[@]}" 2>&1 |
  {
    capture_events || { stop_app; exit 1; }
    stop_app
  }
  mv "$results_directory/states.tsv.new" "$results_directory/states.tsv"
done

bash "$project_directory/tool/input_states_page.sh" "$results_directory"
REMOTE
