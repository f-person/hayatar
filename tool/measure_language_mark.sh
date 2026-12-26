#!/usr/bin/env bash
# Measures iOS's language mark («Ա» in the space bar's corner) in screenshots, on the macOS builder (sips), and writes
# the table reference/keyboard/*/armenian/language-mark.tsv keeps.
# Usage: bash tool/measure_language_mark.sh <output.tsv> <appearance>:<behind>:<screenshot.png>...
# appearance: the keyboard's, light or dark; behind: the app's colour as #RRGGBB. The state is the screenshot's name,
# and the table of its keys must lie beside it (<state>.keys.tsv, as tool/capture_input_states.sh keeps for the iOS
# keyboards). Screenshots are taken at 3 pixels per point.
set -euo pipefail
tools="$(cd "$(dirname "$0")" && pwd)/language_mark"
output="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
shift
ssh -o BatchMode=yes builder "bash -s -- $(printf '%q ' "$tools" "$output" "$@")" <<'REMOTE'
set -euo pipefail
tools="$1" output="$2"
shift 2
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
{
  echo "# iOS's language mark per screenshot, written by tool/measure_language_mark.sh on $(date +%F)."
  python3 "$tools/measure_mark.py" header
} > "$output"
for specification in "$@"; do
  appearance="${specification%%:*}" rest="${specification#*:}"
  behind="${rest%%:*}" image="${rest#*:}"
  state="$(basename "$image" .png)"
  sips -s format bmp "$image" --out "$scratch/image.bmp" >/dev/null 2>&1 || { echo "$image: unreadable" >&2; continue; }
  python3 "$tools/measure_mark.py" row "$scratch/image.bmp" "${image%.png}.keys.tsv" 3 "$appearance" "$behind" "$state" >> "$output"
done
REMOTE
