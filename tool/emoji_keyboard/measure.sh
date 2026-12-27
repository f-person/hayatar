#!/usr/bin/env bash
# Measures the screenshots of a run of tool/capture_emoji_keyboard.sh into the reference tables (measure.py). The
# builder converts the screenshots measure.py reads to BMP; the BMPs are removed afterwards.
# Usage: bash tool/emoji_keyboard/measure.sh <run folder> <reference folder> <appearance>
set -euo pipefail
run_directory="$1" reference_directory="$2" appearance="$3"

ssh -o BatchMode=yes builder "bash -s -- $(printf '%q' "$run_directory")" <<'REMOTE'
set -euo pipefail
cd "$1"
for screenshot in panel/[0-9][0-9]-rest.png panel/[0-9][0-9]-category-[0-9].png \
  search/[0-9][0-9]-field-settled.png search/[0-9][0-9]-q-kat.png search/[0-9][0-9]-q-none.png search/[0-9][0-9]-but.png search/[0-9][0-9]-but-after.png \
  searchlook/[0-9][0-9]-field-settled.png searchlook/[0-9][0-9]-q-kat.png searchlook/[0-9][0-9]-nomatch.png \
  tones/[0-9][0-9]-rest.png tones/[0-9][0-9]-after-tone.png tones/[0-9][0-9]-menu.png tones/[0-9][0-9]-menu-again.png; do
  [ -f "$screenshot" ] || continue
  sips -s format bmp "$screenshot" --out "${screenshot%.png}.bmp" >/dev/null
done
REMOTE
python3 "$(dirname "$0")/measure.py" "$run_directory" "$reference_directory" "$appearance"
find "$run_directory" -name '*.bmp' -delete
