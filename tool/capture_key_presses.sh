#!/usr/bin/env bash
# Screenshots keys while they are held down, on each keyboard, to show the popup above a pressed key,
# the alternatives of a long press and the pressed look of the other keys. A script holds the key
# while a burst of screenshots is taken; the frames of one hold are kept side by side.
# Usage: bash tool/capture_key_presses.sh [simulator name]
#
# Settings (environment variables, all optional):
#   KEYBOARDS    keyboards to capture, in page order       default: "english armenian hayatar"
#   KEYS         keys to hold, by the driver's names        default: "ա shift delete space return more"
#                (a letter is looked up on each keyboard; English gets the key in the same place)
#   THEME        standard | brown | darkRed | teal | pink | carrot | red | orange | yellow | green | blue | violet keyboard theme                default: standard
#   BACKDROP     RRGGBB colour, or bars for eight colours, behind the keyboard   default: none
#   SKIP_BUILD   1 = use the hayatar build already installed
#
# Results: misc/key-presses/<simulator>[-backdrop<backdrop>][-<theme>]/index.html and the frames beside it
set -euo pipefail

simulator_name="${1:-iPhone 18 Pro}"
project_directory="$(cd "$(dirname "$0")/.." && pwd)"
theme="${THEME:-standard}"
case "$theme" in standard | brown | darkRed | teal | pink | carrot | red | orange | yellow | green | blue | violet) ;; *) echo "unknown THEME: $theme" >&2; exit 1 ;; esac
results_directory="$project_directory/misc/key-presses/$(printf '%s' "$simulator_name" | tr 'A-Z ' 'a-z-' | tr -d '()')"
backdrop="${BACKDROP:-}"
[ -z "$backdrop" ] || results_directory="$results_directory-backdrop$backdrop"
[ "$theme" = standard ] || results_directory="$results_directory-$theme"
simulator_tools=/mnt/claude-config/skills/ios-simulator/scripts
source "$project_directory/tool/lib/simulator.sh"

[ "${SKIP_BUILD:-0}" = 1 ] || run_app_in_simulator "$project_directory" "$simulator_name"
staged_simulator_tools="$(stage_simulator_tools)"

ssh -o BatchMode=yes builder "bash -s -- $(printf "%q %q %q %q %q %q %q %q" "$simulator_name" \
  "${KEYBOARDS:-english armenian hayatar}" "${KEYS:-ա shift delete space return more}" "$results_directory" "$project_directory" "$staged_simulator_tools" "$theme" "$backdrop")" <<'REMOTE'
set -euo pipefail
simulator_name="$1" keyboards="$2" keys="$3" results_directory="$4" project_directory="$5" simulator_tools="$6" theme="$7" backdrop="$8"
backdrop_arguments=()
[ -z "$backdrop" ] || backdrop_arguments=(-inputStateCaptureBackdrop "$backdrop")
source "$project_directory/tool/lib/simulator.sh"
state_id=keyboardType.default
hold_seconds=3
frame_count=7
frame_interval=0.5
console="$(mktemp)"
work_directory="$(mktemp -d)"
trap 'stop_app; rm -rf "$console" "$work_directory" "$simulator_tools"' EXIT

xcrun simctl bootstatus "$simulator_name" -b >/dev/null
rm -rf "$results_directory"
mkdir -p "$results_directory"
: > "$results_directory/keyboards.tsv"

for keyboard in $keyboards; do
  select_keyboard "$keyboard"
  printf '%s\t%s\n' "$keyboard" "$keyboard_name" >> "$results_directory/keyboards.tsv"
  mkdir -p "$results_directory/$keyboard"
  driver_options=()
  if [ "$keyboard_kind" != system ]; then
    drawn_keys_file="$(xcrun simctl get_app_container "$simulator_name" "$bundle_identifier" groups | cut -f2 | head -1)/drawn-keys.tsv"
    rm -f "$drawn_keys_file"
    driver_options=(--drawn-keys "$drawn_keys_file")
  fi
  for key in $keys; do
    # Every hold starts from the same fresh field, so one key's effect does not change the next picture.
    stop_app
    : > "$console"
    xcrun simctl launch --console "$simulator_name" "$bundle_identifier" \
      -inputStateCaptureKeyboard "$keyboard_language" -inputStateCaptureOnly "$state_id" \
      -inputStateCaptureTheme "$theme" ${backdrop_arguments[@]+"${backdrop_arguments[@]}"} > "$console" 2>&1 < /dev/null &
    waited=0
    until grep -q $'^CAPTURE\tready\t'"$state_id"$'\t' "$console"; do
      sleep 1
      waited=$((waited + 1))
      [ "$waited" -lt 40 ] || { echo "$keyboard: $state_id never became ready" >&2; exit 1; }
    done
    held_key="$key"
    [ "$keyboard" != english ] || [ "$key" != ա ] || held_key=a
    perl "$simulator_tools/keyboard_driver.pl" ${driver_options[@]+"${driver_options[@]}"} "$simulator_name" "$work_directory" \
      "hold:$held_key:$hold_seconds" > /dev/null 2>"$work_directory/driver.log" < /dev/null &
    driver=$!
    for frame in $(seq 1 "$frame_count"); do
      sleep "$frame_interval"
      simulator_screenshot "$simulator_name" "$results_directory/$keyboard/$key-$frame.png" || true
    done
    wait "$driver" || { echo "$keyboard $key: $(cat "$work_directory/driver.log")" >&2; }
    echo "$keyboard $key"
  done
done

# What each hold changed on screen, measured against the first frame, which is taken before the touch.
printf 'keyboard\tkey\tframe\tx\ty\twidth\theight\tchanged_share\tcolour\tsecond_colour\n' > "$results_directory/presses.tsv"
for keyboard in $keyboards; do
  for key in $keys; do
    bitmaps=()
    for frame in $(seq 1 "$frame_count"); do
      [ -f "$results_directory/$keyboard/$key-$frame.png" ] || continue
      sips -s format bmp "$results_directory/$keyboard/$key-$frame.png" --out "$work_directory/frame-$frame.bmp" >/dev/null
      bitmaps+=("$work_directory/frame-$frame.bmp")
    done
    [ "${#bitmaps[@]}" -gt 1 ] || continue
    pixel_width="$(sips -g pixelWidth "${bitmaps[0]}" | awk '/pixelWidth/ { print $2 }')"
    pixel_height="$(sips -g pixelHeight "${bitmaps[0]}" | awk '/pixelHeight/ { print $2 }')"
    printf '%s\t%s\t%s\n' "$keyboard" "$key" "$(perl "$project_directory/tool/measure_key_press.pl" 3 "$((pixel_height * 45 / 300))" "${bitmaps[@]}")" \
      >> "$results_directory/presses.tsv"
  done
done

read_keyboard_name() { awk -F'\t' -v key="$1" '$1 == key { print $2 }' "$results_directory/keyboards.tsv"; }
embedded_frame() {
  sips --resampleWidth 402 -s format jpeg -s formatOptions 70 "$1" --out "$work_directory/scaled.jpg" >/dev/null
  height="$(sips -g pixelHeight "$work_directory/scaled.jpg" | awk '/pixelHeight/ { print $2 }')"
  sips -c "$((height * 55 / 100))" 402 --cropOffset "$((height * 45 / 100))" 0 "$work_directory/scaled.jpg" --out "$work_directory/cropped.jpg" >/dev/null
  base64 -i "$work_directory/cropped.jpg" | tr -d '\n'
}

{
  cat <<'HTML'
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Keys while held</title>
<style>
  :root { color-scheme: light dark; --page: #f4f4f1; --card: #ffffff; --ink: #1d1d1b; --muted: #66665f; --line: #deded8; }
  @media (prefers-color-scheme: dark) { :root { --page: #161615; --card: #222220; --ink: #ecece7; --muted: #a3a39c; --line: #3a3a36; } }
  body { margin: 0; background: var(--page); color: var(--ink); font: 14px/1.45 -apple-system, "Segoe UI", system-ui, sans-serif; }
  main { padding: 24px; }
  h1 { font-size: 24px; margin: 0 0 4px; }
  h2 { font-size: 17px; margin: 28px 0 8px; }
  p { color: var(--muted); margin: 0 0 8px; max-width: 80ch; }
  .hold { background: var(--card); border: 1px solid var(--line); border-radius: 10px; padding: 10px; margin-bottom: 10px; }
  .hold h3 { margin: 0 0 6px; font-size: 14px; }
  .frames { display: flex; gap: 6px; overflow-x: auto; }
  .frames img { height: 240px; width: auto; border-radius: 5px; border: 1px solid var(--line); }
</style>
</head>
<body>
<main>
<h1>Keys while held</h1>
<p>Each strip is one key held for 3 seconds, photographed every half second from before the touch to after the release. The touch begins one to two seconds in, so the first frames show the keyboard at rest.</p>
HTML
  for key in $keys; do
    printf '<h2>%s</h2>\n' "$key"
    for keyboard in $keyboards; do
      measured="$(awk -F'\t' -v keyboard="$keyboard" -v key="$key" '$1 == keyboard && $2 == key && $4 != "" { printf "changed area %s × %s pt at %s, %s; colours %s %s (frame %d)", $6, $7, $4, $5, $9, $10, $3 + 1 }' "$results_directory/presses.tsv")"
      printf '<div class="hold"><h3>%s</h3><p>%s</p><div class="frames">' "$(read_keyboard_name "$keyboard")" "${measured:-nothing changed on screen}"
      for frame in $(seq 1 "$frame_count"); do
        [ -f "$results_directory/$keyboard/$key-$frame.png" ] || continue
        printf '<img alt="frame %s" src="data:image/jpeg;base64,%s">' "$frame" "$(embedded_frame "$results_directory/$keyboard/$key-$frame.png")"
      done
      printf '</div></div>\n'
    done
  done
  printf '</main>\n</body>\n</html>\n'
} > "$work_directory/index.html"
cp "$work_directory/index.html" "$results_directory/index.html"
echo "$results_directory/index.html"
REMOTE
