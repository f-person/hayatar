#!/usr/bin/env bash
# Taps the keyboard's microphone key on an iOS simulator of the macOS builder and prints what its listening passed
# (starting, loaded <time and memory>, listening, text <words>, failed <reason>, idle), then the memory of the extension
# and of the processes WebKit runs for the page that listens and recognises.
# The builder has no audio device and WebKit moves no sound without one, so the page hears a recording in the
# microphone's place: fails unless words came out of it. With AUDIO=microphone it fails unless the keyboard came to listen.
# The model files are put where the app will download them to: the speech detector from the tinyasr
# checkout, the model from the TinyASR one, both beside this project.
# Usage: bash tool/check_voice_capture.sh [simulator name]
#   AUDIO        a recording to hear, 16 kHz mono 16-bit little-endian without a header, or `microphone`
#                default: the English sentence FluidVoice ships (the Armenian model makes Armenian letters of it)
#   REPEAT       hear the recording this many times over, 0.8 s of silence between: a long dictation   default: 1
#   PACE         fast = as fast as the engine takes it, speech = at the pace of speech                 default: fast
#   THREADS      threads the engine may use                                                            default: the keyboard's own
#   SAMPLE       seconds between two readings of memory while it is heard                              default: 10
#   VIDEO        a file under the project to record the simulator's screen into
#   SKIP_BUILD   1 = use the hayatar build already installed
set -euo pipefail

simulator_name="${1:-iPhone 18 Pro}"
video="${VIDEO:-}"
sources="$(cd "$(dirname "$0")/../.." && pwd)"
audio="${AUDIO:-$sources/FluidVoice/Sources/Fluid/Resources/speech-model-check.pcm}"
project_directory="$(cd "$(dirname "$0")/.." && pwd)"
simulator_tools=/mnt/claude-config/skills/ios-simulator/scripts
source "$project_directory/tool/lib/simulator.sh"

[ "${SKIP_BUILD:-0}" = 1 ] || run_app_in_simulator "$project_directory" "$simulator_name"
staged_simulator_tools="$(stage_simulator_tools)"

ssh -o BatchMode=yes builder "bash -s -- $(printf "%q %q %q %q %q %q %q %q %q %q" "$simulator_name" "$project_directory" "$video" "$staged_simulator_tools" "$sources" "$audio" "${REPEAT:-1}" "${PACE:-fast}" "${SAMPLE:-10}" "${THREADS:-}")" <<'REMOTE'
set -euo pipefail
simulator_name="$1" project_directory="$2" video="$3" simulator_tools="$4" sources="$5" audio="$6" repeat="$7" pace="$8" sample="$9" threads="${10}"
source "$project_directory/tool/lib/simulator.sh"
staging="$(mktemp -d)"
recorder=""
trap '[ -z "$recorder" ] || kill -INT "$recorder" 2>/dev/null || true; stop_app; rm -rf "$staging" "$simulator_tools"' EXIT

xcrun simctl bootstatus "$simulator_name" -b >/dev/null
device="$(xcrun simctl list devices available | awk -v name="$simulator_name" 'index($0, "    " name " (") == 1 && match($0, /[0-9A-F-]{36}/) { print substr($0, RSTART, RLENGTH); exit }')"
select_keyboard hayatar
stop_app
pkill -9 -f "$device.*HayatarKeyboard.appex" || true
xcrun simctl privacy "$simulator_name" grant microphone "$bundle_identifier"
container="$(xcrun simctl get_app_container "$simulator_name" "$bundle_identifier" groups | cut -f2 | head -1)"
states="$container/voice-capture.tsv"
drawn_keys="$container/drawn-keys.tsv"
rm -f "$states" "$drawn_keys"
rm -rf "$container/voice"
mkdir -p "$container/voice"
cp "$sources/tinyasr-runtime/models/silero_vad.onnx.gz" "$sources/TinyASR/models/ka-hy.tzf.gz" "$container/voice/"
if [ "$audio" != microphone ]; then
  for ((round = 0; round < repeat; round++)); do cat "$audio"; head -c 25600 /dev/zero; done > "$container/voice/test-audio.pcm"
  [ "$pace" != speech ] || touch "$container/voice/test-at-speech-pace"
  [ -z "$threads" ] || echo "$threads" > "$container/voice/test-threads"
fi

if [ -n "$video" ]; then
  xcrun simctl io "$simulator_name" recordVideo --codec h264 --force "$staging/screen.mp4" >/dev/null 2>&1 &
  recorder=$!
  sleep 1
fi
# The app reports every change of the field's text, with its time: the words as they came and went.
xcrun simctl launch --console "$simulator_name" "$bundle_identifier" -inputStateCaptureKeyboard "$keyboard_language" \
  -inputStateCaptureOnly keyboardType.default -inputStateCaptureSuggestions on -inputStateCaptureSelectionReport 1 > "$staging/console" 2>&1 < /dev/null &

reached() { grep -q "^$1	" "$states" 2>/dev/null; }
wait_until() { local waited=0; until "$@" || [ "$waited" -ge 120 ]; do sleep 0.5; waited=$((waited + 1)); done; }
tap_microphone() { perl "$simulator_tools/keyboard_driver.pl" --drawn-keys "$drawn_keys" "$device" "$staging/driver" tap:microphone < /dev/null > /dev/null; }
megabytes() { footprint --format bytes "$1" 2>/dev/null | awk '/phys_footprint:/ { printf "%.1f MB", $2 / 1048576; exit }'; }
keyboard_shows_microphone() { grep -q "^microphone	" "$drawn_keys" 2>/dev/null; }

wait_until keyboard_shows_microphone
keyboard_shows_microphone || { echo "the keyboard shows no microphone key" >&2; exit 1; }
# A person looks for the key first: the page the keyboard makes ready when it opens has that time too.
sleep 3
tap_microphone
loaded_or_failed() { reached loaded || reached failed; }
wait_until loaded_or_failed
# The page's processes go with the page, so memory is read while it listens.
extension="$(pgrep -f "$device.*HayatarKeyboard.appex/HayatarKeyboard" | head -1 || true)"
read_memory() {
[ -z "$extension" ] || printf 'memory\tkeyboard extension\t%s\n' "$(megabytes "$extension")"
ps -axo pid=,command= | awk 'match($0, /com\.apple\.WebKit\.(WebContent|GPU|Networking)/) { print $1, substr($0, RSTART, RLENGTH) }' | while read -r process name; do
  printf 'memory\t%s (pid %s)\t%s\n' "${name##*/}" "$process" "$(megabytes "$process")"
done
}
idle_or_failed() { reached idle || reached failed; }
sleep 2
read_memory
if [ "$repeat" -gt 1 ]; then
  until idle_or_failed || [ "$SECONDS" -gt $((repeat * 8 + 180)) ]; do sleep "$sample"; idle_or_failed || { printf 'after\t%s s\n' "$SECONDS"; read_memory; }; done
fi
simulator_screenshot "$simulator_name" "$project_directory/misc/voice/listening.png" || true
if [ "$audio" = microphone ]; then reached failed || tap_microphone; fi
wait_until idle_or_failed
sleep 1
simulator_screenshot "$simulator_name" "$project_directory/misc/voice/heard.png" || true
cat "$states" 2>/dev/null || echo "the keyboard wrote no state"
awk -F'\t' '$1 == "CAPTURE" && $2 == "selection" { print $3 "\t" $NF }' "$staging/console" > "$project_directory/misc/voice/field.tsv" || true
printf 'field\t%s changes, at the end: %s\n' "$(wc -l < "$project_directory/misc/voice/field.tsv" | tr -d " ")" "$(tail -1 "$project_directory/misc/voice/field.tsv" | cut -f2)"

if [ -n "$recorder" ]; then
  sleep 1; kill -INT "$recorder"; wait "$recorder" 2>/dev/null || true; recorder=""
  mkdir -p "$(dirname "$project_directory/$video")" && cp "$staging/screen.mp4" "$project_directory/$video"
fi
if [ "$audio" = microphone ]; then reached listening && reached idle; else reached text; fi
REMOTE
