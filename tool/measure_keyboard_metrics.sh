#!/usr/bin/env bash
# Measures every key of the iOS keyboards in a capture of tool/capture_input_states.sh (visible box,
# corner radius, colours, shadow, glyph) and builds a page that compares the keyboards.
# Usage: bash tool/measure_keyboard_metrics.sh [capture folder name]      default: iphone-18-pro-light
#
# Results: reference/keyboard/<simulator>-ios<version>/<keyboard>/metrics-<appearance>/<state>.tsv (tracked)
#          .../<keyboard>/suggestion-bar-<appearance>/<state>.tsv: what is drawn above the keys (tracked)
#          reference/keyboard/<simulator>-ios<version>/screen.tsv: the screen's width and height in points, pixels per point (tracked)
#          misc/keyboard-metrics/<simulator>-ios<version>-<appearance>/index.html
set -euo pipefail

capture_name="${1:-iphone-18-pro-light}"
project_directory="$(cd "$(dirname "$0")/.." && pwd)"
capture_directory="$project_directory/misc/input-states/$capture_name"
appearance="${capture_name##*-}"
run_name="${capture_name%-*}-ios$(cat "$capture_directory/ios-version.txt")"
reference_directory="$project_directory/reference/keyboard/$run_name"

ssh -o BatchMode=yes builder "bash -s -- $(printf "%q %q %q %q" \
  "$capture_directory" "$reference_directory" "$appearance" "$project_directory")" <<'REMOTE'
set -euo pipefail
capture_directory="$1" reference_directory="$2" appearance="$3" project_directory="$4"
read -r screen_width screen_height < "$capture_directory/screen.tsv"
bitmap="$(mktemp -d)/screenshot.bmp"
trap 'rm -rf "$(dirname "$bitmap")"' EXIT

while IFS=$'\t' read -r keyboard _ kind; do
  [ "$kind" = system ] || continue
  metrics_directory="$reference_directory/$keyboard/metrics-$appearance"
  rm -rf "$metrics_directory"
  mkdir -p "$metrics_directory"
  bar_directory="$reference_directory/$keyboard/suggestion-bar-$appearance"
  rm -rf "$bar_directory"
  mkdir -p "$bar_directory"
  for keys in "$capture_directory/$keyboard"/*.keys.tsv; do
    state_id="$(basename "$keys" .keys.tsv)"
    screenshot="$capture_directory/$keyboard/$state_id.png"
    sips -s format bmp "$screenshot" --out "$bitmap" >/dev/null
    pixel_width="$(sips -g pixelWidth "$screenshot" | awk '/pixelWidth/ { print $2 }')"
    # A screen such as the iPhone 13 mini's shows 3 pixels a point on fewer pixels, so the ratio is no whole number.
    pixels_per_point="$(awk -v pixels="$pixel_width" -v points="$screen_width" 'BEGIN { print pixels / points }')"
    printf '%s\t%s\t%s\n' "$screen_width" "$screen_height" "$pixels_per_point" > "$reference_directory/screen.tsv"
    perl "$project_directory/tool/measure_keyboard_metrics.pl" "$bitmap" "$keys" "$pixels_per_point" \
      > "$metrics_directory/$state_id.tsv"
    keyboard_top="$(awk -F'\t' -v id="$state_id" '$1 == id { print $2 }' "$capture_directory/$keyboard.tsv")"
    first_row_top="$(sort -t$'\t' -k4,4n "$keys" | head -1 | cut -f4)"
    [ -z "$keyboard_top" ] || [ -z "$first_row_top" ] || perl "$project_directory/tool/measure_suggestion_bar.pl" \
      "$bitmap" "$keyboard_top" "$first_row_top" "$pixels_per_point" > "$bar_directory/$state_id.tsv"
  done
  echo "$keyboard: $(ls "$metrics_directory" | wc -l | tr -d ' ') states measured"
done < "$capture_directory/keyboards.tsv"
REMOTE

page_directory="$project_directory/misc/keyboard-metrics/$run_name-$appearance"
mkdir -p "$page_directory"
perl "$project_directory/tool/keyboard_metrics_page.pl" "$reference_directory" "$appearance" "$capture_directory/keyboards.tsv" \
  > "$page_directory/index.html"
echo "$page_directory/index.html"
