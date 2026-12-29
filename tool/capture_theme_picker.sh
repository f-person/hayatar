#!/usr/bin/env bash
# Screenshots the app's theme picker on one page per theme, on an iOS simulator of the macOS builder.
# Usage: bash tool/capture_theme_picker.sh [simulator name]
#
# Settings (environment variables, all optional):
#   THEMES       themes to show, by their stored names      default: every theme
#   APPEARANCE   light | dark system appearance             default: light
#   SKIP_BUILD   1 = use the hayatar build already installed
#   Any -inputStateCapture… setting of the app can be passed in SETTINGS, e.g. SETTINGS="-inputStateCaptureKeySize compact"
#
# Results: misc/theme-picker/<simulator>-<appearance>/<theme>.png and index.html
set -euo pipefail

simulator_name="${1:-iPhone 18 Pro}"
appearance="${APPEARANCE:-light}"
themes="${THEMES:-standard brown darkRed teal pink carrot red orange yellow green blue violet}"
settings="${SETTINGS:-}"
project_directory="$(cd "$(dirname "$0")/.." && pwd)"
results_directory="$project_directory/misc/theme-picker/$(printf '%s' "$simulator_name" | tr 'A-Z ' 'a-z-' | tr -d '()')-$appearance"
simulator_tools=/mnt/claude-config/skills/ios-simulator/scripts
source "$project_directory/tool/lib/simulator.sh"

[ "${SKIP_BUILD:-0}" = 1 ] || run_app_in_simulator "$project_directory" "$simulator_name"
staged_simulator_tools="$(stage_simulator_tools)"

ssh -o BatchMode=yes builder "bash -s -- $(printf "%q %q %q %q %q %q %q" "$simulator_name" "$results_directory" "$project_directory" \
  "$staged_simulator_tools" "$appearance" "$themes" "$settings")" <<'REMOTE'
set -euo pipefail
simulator_name="$1" results_directory="$2" project_directory="$3" simulator_tools="$4" appearance="$5" themes="$6" settings="$7"
source "$project_directory/tool/lib/simulator.sh"
trap 'stop_app; rm -rf "$simulator_tools"' EXIT

xcrun simctl bootstatus "$simulator_name" -b >/dev/null
xcrun simctl ui "$simulator_name" appearance "$appearance"
rm -rf "$results_directory"
mkdir -p "$results_directory"
{
  echo '<!doctype html><meta charset="utf-8"><title>Theme picker</title>'
  echo '<style>body{font:14px -apple-system,sans-serif;margin:20px;background:#f4f4f6}figure{display:inline-block;margin:0 14px 20px 0}img{width:260px;border-radius:18px;box-shadow:0 1px 5px #0003}figcaption{margin-top:6px}</style>'
} > "$results_directory/index.html"
for theme in $themes; do
  stop_app
  # shellcheck disable=SC2086
  xcrun simctl launch "$simulator_name" "$bundle_identifier" -themePickerShows "$theme" $settings >/dev/null
  sleep 15
  simulator_screenshot "$simulator_name" "$results_directory/$theme.png"
  echo "<figure><img src=\"$theme.png\"><figcaption>$theme</figcaption></figure>" >> "$results_directory/index.html"
  echo "$theme"
done
echo "$results_directory/index.html"
REMOTE
