#!/usr/bin/env bash
# Screenshots Hayatar with the iOS Armenian layout and compact keys on a simulator, measures every key from the
# pixels and lists how far each key above the bottom row lies from the same key of iOS Armenian, measured before by
# tool/measure_ios_armenian_on_devices.sh. The bottom row holds Hayatar's own keys, so only its top and height count.
# Usage: bash tool/compare_with_ios_armenian.sh [simulator name]...     default: every simulator measured
#
# Settings (environment variables, all optional):
#   ORIENTATIONS  default: "portrait landscape"
#   SKIP_BUILD    1 = use the hayatar build already installed
#
# Results: misc/ios-armenian-comparison/<simulator>[-landscape]/ (screenshot.png, hayatar.tsv, differences.tsv)
# The simulator is left with the letter layout and key size it had.
set -uo pipefail

project_directory="$(cd "$(dirname "$0")/.." && pwd)"
simulator_tools=/mnt/claude-config/skills/ios-simulator/scripts
source "$project_directory/tool/lib/simulator.sh"
[ $# -gt 0 ] || set -- "iPhone 13 mini" "iPhone SE 3" "iPhone 17e" "iPhone 16" "iPhone 18 Pro" "iPhone 11" "iPhone Air" "iPhone 16 Plus" "iPhone 18 Pro Max" \
  "iPad mini (A20 Pro)" "iPad Air 11-inch (M4)" "iPad Pro 11-inch (M5)"
failed=()

for simulator_name in "$@"; do
  # A simulator found booted is someone's at work, and is left booted.
  was_booted="$(ssh -o BatchMode=yes builder 'xcrun simctl list devices booted' | grep -cF "    $simulator_name (")"
  [ "${SKIP_BUILD:-0}" = 1 ] || run_app_in_simulator "$project_directory" "$simulator_name" > /dev/null || { failed+=("$simulator_name build"); continue; }
  for orientation in ${ORIENTATIONS:-portrait landscape}; do
    run_name="$(printf '%s' "$simulator_name" | tr 'A-Z ' 'a-z-' | tr -d '()')"
    [ "$orientation" = portrait ] || run_name="$run_name-$orientation"
    ssh -o BatchMode=yes builder "bash -s -- $(printf "%q %q %q %q" "$simulator_name" "$orientation" "$run_name" "$project_directory")" <<'REMOTE' || failed+=("$simulator_name $orientation")
set -euo pipefail
simulator_name="$1" orientation="$2" run_name="$3" project_directory="$4"
bundle_identifier=dev.fperson.hayatar
stop_app() { xcrun simctl terminate "$simulator_name" "$bundle_identifier" >/dev/null 2>&1 || true; }
state_id=keyboardType.default
reference_directory="$(ls -d "$project_directory/reference/keyboard/$run_name-ios"* | head -1)"
reference="$reference_directory/armenian/metrics-light/$state_id.tsv"
[ -f "$reference" ] || { echo "$run_name: iOS Armenian was not measured here" >&2; exit 1; }
results_directory="$project_directory/misc/ios-armenian-comparison/$run_name"
work_directory="$(mktemp -d)"
trap 'stop_app; rm -rf "$work_directory"' EXIT
mkdir -p "$results_directory"

xcrun simctl bootstatus "$simulator_name" -b >/dev/null
xcrun simctl ui "$simulator_name" appearance light
# An iPad is turned as a device; an iPhone by the app, which leaves it lying on its side for the next run.
device_orientation=portrait
case "$simulator_name" in iPad*) [ "$orientation" = portrait ] || device_orientation=landscapeLeft ;; esac
python3 "$project_directory/tool/turn_simulator.py" "$simulator_name" "$device_orientation"
identifier="$bundle_identifier.Armenian"
xcrun simctl spawn "$simulator_name" defaults read .GlobalPreferences AppleKeyboards | grep -qF "\"$identifier\"" \
  || xcrun simctl spawn "$simulator_name" defaults write .GlobalPreferences AppleKeyboards -array-add "$identifier"
xcrun simctl spawn "$simulator_name" defaults write com.apple.keyboard.preferences KeyboardLastUsedForLanguage -dict-add hy "$identifier"
group_container="$(xcrun simctl get_app_container "$simulator_name" "$bundle_identifier" groups | cut -f2 | head -1)"
drawn_keys_file="$group_container/drawn-keys.tsv"
settings_file="$group_container/Library/Preferences/group.dev.fperson.hayatar.shareddefaults.plist"
setting() { /usr/libexec/PlistBuddy -c "Print :$1" "$settings_file" 2>/dev/null || echo "$2"; }
layout_before="$(setting layout phonetic)" key_size_before="$(setting keySize standard)"

# show_keyboard <layout> <key size>: opens the state's field with these settings and waits for the keyboard.
show_keyboard() {
  local arguments=(-inputStateCaptureKeyboard armenian -inputStateCaptureOnly "$state_id" -inputStateCaptureLayout "$1" -inputStateCaptureKeySize "$2")
  [ "$orientation" = portrait ] || arguments+=(-inputStateCaptureOrientation "$orientation")
  stop_app
  rm -f "$drawn_keys_file"
  xcrun simctl launch --console "$simulator_name" "$bundle_identifier" "${arguments[@]}" > "$work_directory/console" 2>&1 < /dev/null &
  local waited=0
  until grep -q $'^CAPTURE\tready\t'"$state_id"$'\t' "$work_directory/console" && [ -s "$drawn_keys_file" ]; do
    sleep 1
    waited=$((waited + 1))
    [ "$waited" -lt 90 ] || { echo "$run_name: the keyboard never showed its keys" >&2; cat "$work_directory/console" >&2; return 1; }
  done
  sleep 2
}

# Right after a boot iOS may show its own keyboard while the extension starts.
show_keyboard iosArmenian compact 2>/dev/null || show_keyboard iosArmenian compact
xcrun simctl io "$simulator_name" screenshot "$work_directory/screenshot.png" >/dev/null 2>&1
cp "$work_directory/screenshot.png" "$results_directory/screenshot.png"
cp "$drawn_keys_file" "$results_directory/drawn-keys.tsv"
show_keyboard "$layout_before" "$key_size_before" || true
stop_app
[ "$orientation" = portrait ] || python3 "$project_directory/tool/turn_simulator.py" "$simulator_name" portrait || true

read -r screen_width _ pixels_per_point < "$reference_directory/screen.tsv"
sips -s format bmp "$results_directory/screenshot.png" --out "$work_directory/screenshot.bmp" >/dev/null
# The key table lists drawn boxes from the keyboard's own top; a touch area reaches into the gaps around its key, where
# the background shows. How far down the screen the keyboard's top lies is read off the picture: the first key is
# measured at every pixel row around the keyboard frame's top the app reported, and the row where it measures as drawn is it.
# iOS centres the keyboard's view on the screen; on a phone on its side the view is narrower than the screen, and
# its width is what the first row's keys leave free on both sides alike.
view_left="$(awk -F'\t' -v screen="$screen_width" 'NR == 1 { first = $3; top = $4 } $4 == top { last = $3 + $5 } END { printf "%.4f", (screen - last - first) / 2 }' "$results_directory/drawn-keys.tsv")"
# A screenshot scaled down from the pixels iOS drew, as the iPhone 13 mini's, blurs every edge over two of its own.
slack_pixels="$(awk -v scale="$pixels_per_point" 'BEGIN { print (scale == int(scale) ? 0.6 : 2.1) }')"
frame_top="$(awk -F'\t' -v id="$state_id" '$1 == "CAPTURE" && $2 == "ready" && $3 == id { print $4 }' "$work_directory/console" | tail -1)"
awk -F'\t' -v OFS='\t' -v top="${frame_top:-0}" -v scale="$pixels_per_point" 'NR == 1 {
  for (step = 0; step < 300 * scale; step++) { offset = top - 120 + step / scale; print offset, $2, $3 + left - 2.4, $4 + offset - 0.9, $5 + 4.8, $6 + 3.3 }
}' left="$view_left" "$results_directory/drawn-keys.tsv" > "$work_directory/candidates.tsv"
keyboard_top="$(perl "$project_directory/tool/measure_keyboard_metrics.pl" "$work_directory/screenshot.bmp" "$work_directory/candidates.tsv" "$pixels_per_point" |
  awk -F'\t' -v scale="$pixels_per_point" -v slack="$slack_pixels" 'NR == FNR { if (FNR == 1) { y = $4; height = $6 } next }
    FNR > 1 && $8 != "" { top = $8 - $1 - y; tall = $10 - height
      if (top < 0) top = -top; if (tall < 0) tall = -tall
      if (found == "" && top < slack / scale && tall < slack / scale) found = $1 }
    END { print found }' "$results_directory/drawn-keys.tsv" -)"
[ -n "$keyboard_top" ] || { echo "$run_name: Hayatar's first key was not found on the screenshot" >&2; exit 1; }
awk -F'\t' -v OFS='\t' -v top="$keyboard_top" -v left="$view_left" '$6 > 24 { print $1, $2, $3 + left - 2.4, $4 + top - 0.9, $5 + 4.8, $6 + 3.3 }' "$results_directory/drawn-keys.tsv" > "$work_directory/keys.tsv"
perl "$project_directory/tool/measure_keyboard_metrics.pl" "$work_directory/screenshot.bmp" "$work_directory/keys.tsv" "$pixels_per_point" \
  > "$results_directory/hayatar.tsv"

# Keys are matched by their place in the table: every key above Hayatar's bottom row has iOS's key of the same place.
upper_keys="$(awk -F'\t' 'NR > 1 { y[NR] = $8; if ($8 > lowest) lowest = $8 } END { for (row in y) if (y[row] < lowest) count++; print count }' "$results_directory/hayatar.tsv")"
awk -F'\t' -v OFS='\t' -v upper="$upper_keys" '
  NR == FNR { if (FNR > 1) { count++; x[count] = $7; y[count] = $8; width[count] = $9; height[count] = $10; name[count] = $1 } next }
  FNR == 1 { print "key", "ios_x", "x", "ios_width", "width", "ios_y", "y", "ios_height", "height", "glyph_height", "worst"; next }
  { row = FNR - 1 }
  row == 1 { offset = y[1] - $8 }
  row <= upper {
    worst = 0
    split(x[row] - $7 " " width[row] - $9 " " y[row] - $8 - offset " " height[row] - $10, differences, " ")
    for (i in differences) { difference = differences[i] < 0 ? -differences[i] : differences[i]; if (difference > worst) worst = difference }
    if (worst > largest) largest = worst
    print name[row], x[row], $7, width[row], $9, y[row], $8 + offset, height[row], $10, $17, sprintf("%.2f", worst)
  }
  row > upper {
    difference = y[count] - $8 - offset; if (difference < 0) difference = -difference
    other = height[count] - $10; if (other < 0) other = -other
    if (other > difference) difference = other
    if (difference > largest) largest = difference
    print "bottom row " $1, "", $7, "", $9, y[count], $8 + offset, height[count], $10, $17, sprintf("%.2f", difference)
  }
  END {
    distance = offset < 0 ? -offset : offset
    side = offset < 0 ? "lower" : "higher"
    printf("%s: %d keys, the furthest %.2f pt from iOS Armenian (a pixel is %.2f pt); Hayatar sits %.2f pt %s\n", run, FNR - 1, largest, 1 / scale, distance, side) > "/dev/stderr"
  }
' run="$run_name" scale="$pixels_per_point" "$reference" "$results_directory/hayatar.tsv" > "$results_directory/differences.tsv"
REMOTE
  done
  [ "$was_booted" != 0 ] || ssh -o BatchMode=yes builder "xcrun simctl shutdown $(printf %q "$simulator_name")" || true
done

[ ${#failed[@]} -eq 0 ] || { printf 'failed: %s\n' "${failed[@]}" >&2; exit 1; }
