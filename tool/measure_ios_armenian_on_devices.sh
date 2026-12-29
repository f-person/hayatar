#!/usr/bin/env bash
# Captures the iOS Armenian keyboard on several simulators, upright and on its side, and measures every key.
# Usage: bash tool/measure_ios_armenian_on_devices.sh [simulator name]...
#        default: one simulator per screen width iOS 27.2 runs on
#
# Settings (environment variables, all optional):
#   ONLY          states to capture, as tool/capture_input_states.sh takes them   default: keyboardType.default
#   ORIENTATIONS  default: "portrait landscape"
#
# Results: reference/keyboard/<simulator>[-landscape]-ios<version>/armenian/metrics-light/<state>.tsv (tracked)
set -uo pipefail

project_directory="$(cd "$(dirname "$0")/.." && pwd)"
[ $# -gt 0 ] || set -- "iPhone 13 mini" "iPhone SE 3" "iPhone 17e" "iPhone 16" "iPhone 11" "iPhone Air" "iPhone 16 Plus" "iPhone 18 Pro Max" \
  "iPad mini (A20 Pro)" "iPad (A16)" "iPad Air 11-inch (M4)" "iPad Pro 11-inch (M5)" "iPad Air 13-inch (M4)" "iPad Pro 13-inch (M5)"
failed=()

# iOS shows only English on a simulator whose keyboard list was never opened, whatever the list holds.
list_keyboards_as_settings_would() {
  ssh -o BatchMode=yes builder "bash -s -- $(printf %q "$1")" <<'REMOTE'
set -euo pipefail
simulator_name="$1"
xcrun simctl bootstatus "$simulator_name" -b >/dev/null
[ "$(xcrun simctl spawn "$simulator_name" defaults read .GlobalPreferences AppleKeyboardsExpanded 2>/dev/null)" = 1 ] && exit 0
xcrun simctl spawn "$simulator_name" defaults write .GlobalPreferences AppleKeyboards -array "en_US@sw=QWERTY;hw=Automatic" "hy@sw=Armenian;hw=Automatic"
xcrun simctl spawn "$simulator_name" defaults write .GlobalPreferences AppleKeyboardsExpanded -int 1
xcrun simctl shutdown "$simulator_name"
xcrun simctl bootstatus "$simulator_name" -b >/dev/null
REMOTE
}

# An iPad is turned as a device: it ignores the app's request to turn, which is what turns an iPhone.
turn() {
  local device_orientation=portrait
  [ "$2" = portrait ] || device_orientation=landscapeLeft
  ssh -o BatchMode=yes builder "python3 $(printf '%q %q %q' "$project_directory/tool/turn_simulator.py" "$1" "$device_orientation")"
}

for simulator_name in "$@"; do
  # A simulator found booted is someone's at work, and is left booted.
  was_booted="$(ssh -o BatchMode=yes builder 'xcrun simctl list devices booted' | grep -cF "    $simulator_name (")"
  skip_build=0
  list_keyboards_as_settings_would "$simulator_name" || { failed+=("$simulator_name"); continue; }
  for orientation in ${ORIENTATIONS:-portrait landscape}; do
    capture_name="$(printf '%s' "$simulator_name" | tr 'A-Z ' 'a-z-' | tr -d '()')"
    [ "$orientation" = portrait ] || capture_name="$capture_name-$orientation"
    case "$simulator_name" in iPad*) turn "$simulator_name" "$orientation" || { failed+=("$simulator_name $orientation"); continue; } ;; esac
    if KEYBOARDS=armenian ONLY="${ONLY:-keyboardType.default}" ORIENTATION="$orientation" SKIP_BUILD="$skip_build" \
        bash "$project_directory/tool/capture_input_states.sh" "$simulator_name" \
      && bash "$project_directory/tool/measure_keyboard_metrics.sh" "$capture_name-light"; then
      skip_build=1
    else
      failed+=("$simulator_name $orientation")
    fi
  done
  case "$simulator_name" in iPad*) turn "$simulator_name" portrait || true ;; esac
  [ "$was_booted" != 0 ] || ssh -o BatchMode=yes builder "xcrun simctl shutdown $(printf %q "$simulator_name")" || true
done

[ ${#failed[@]} -eq 0 ] || { printf 'failed: %s\n' "${failed[@]}" >&2; exit 1; }
