#!/usr/bin/env bash
# Screenshots one of the app's pickers, the theme's or the layout's, on one page per choice, on an iOS simulator of
# the macOS builder.
# Usage: bash tool/capture_picker.sh [simulator name]
#
# Settings (environment variables, all optional):
#   PICKER       theme | layout                             default: theme
#   PAGES        choices to show, by their stored names     default: every theme, or every layout the picker offers
#   APPEARANCE   light | dark system appearance             default: light
#   SKIP_BUILD   1 = use the hayatar build already installed
#   Any -inputStateCapture… setting of the app can be passed in SETTINGS, e.g. SETTINGS="-inputStateCaptureKeySize compact"
#
# Results: misc/<picker>-picker/<simulator>-<appearance>/<choice>.png and index.html
set -euo pipefail

simulator_name="${1:-iPhone 18 Pro}"
appearance="${APPEARANCE:-light}"
picker="${PICKER:-theme}"
case "$picker" in
  theme) pages="${PAGES:-standard brown darkRed teal pink carrot red orange yellow green blue violet}" ;;
  layout) pages="${PAGES:-phonetic western typewriter iosArmenian}" ;;
  *) echo "unknown PICKER: $picker" >&2; exit 1 ;;
esac
settings="${SETTINGS:-}"
project_directory="$(cd "$(dirname "$0")/.." && pwd)"
results_directory="$project_directory/misc/$picker-picker/$(printf '%s' "$simulator_name" | tr 'A-Z ' 'a-z-' | tr -d '()')-$appearance"
simulator_tools=/mnt/claude-config/skills/ios-simulator/scripts
source "$project_directory/tool/lib/simulator.sh"

[ "${SKIP_BUILD:-0}" = 1 ] || run_app_in_simulator "$project_directory" "$simulator_name"
staged_simulator_tools="$(stage_simulator_tools)"

ssh -o BatchMode=yes builder "bash -s -- $(printf "%q %q %q %q %q %q %q %q" "$simulator_name" "$results_directory" "$project_directory" \
  "$staged_simulator_tools" "$appearance" "$pages" "$settings" "$picker")" <<'REMOTE'
set -euo pipefail
simulator_name="$1" results_directory="$2" project_directory="$3" simulator_tools="$4" appearance="$5" pages="$6" settings="$7" picker="$8"
source "$project_directory/tool/lib/simulator.sh"
trap 'stop_app; rm -rf "$simulator_tools"' EXIT

xcrun simctl bootstatus "$simulator_name" -b >/dev/null
xcrun simctl ui "$simulator_name" appearance "$appearance"
rm -rf "$results_directory"
mkdir -p "$results_directory"
{
  echo "<!doctype html><meta charset=\"utf-8\"><title>The $picker picker</title>"
  echo '<style>body{font:14px -apple-system,sans-serif;margin:20px;background:#f4f4f6}figure{display:inline-block;margin:0 14px 20px 0}img{width:260px;border-radius:18px;box-shadow:0 1px 5px #0003}figcaption{margin-top:6px}</style>'
} > "$results_directory/index.html"
for page in $pages; do
  stop_app
  # shellcheck disable=SC2086
  xcrun simctl launch "$simulator_name" "$bundle_identifier" "-${picker}PickerShows" "$page" $settings >/dev/null
  sleep 15
  simulator_screenshot "$simulator_name" "$results_directory/$page.png"
  echo "<figure><img src=\"$page.png\"><figcaption>$page</figcaption></figure>" >> "$results_directory/index.html"
  echo "$page"
done
echo "$results_directory/index.html"
REMOTE
