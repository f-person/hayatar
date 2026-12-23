#!/usr/bin/env bash
# Types a fixed text on the real keyboard extensions in a simulator by scripted touches and reads each
# extension process's CPU time and memory, so the KeyboardKit keyboard and the rewritten one are measured
# the same way. Builds the app optimised (Release).
# Usage: bash tool/benchmark/extension/run.sh [simulator name]
#
# Settings (environment variables, all optional):
#   KEYBOARDS    hayatar (KeyboardKit) and/or rewrite     default: "hayatar rewrite"
#   SUGGESTIONS  on and/or off                            default: "on off"
#   SKIP_BUILD   1 = use the build already installed
#   DICTIONARY   the dictionary the keyboards use, a SpellCheckDictionary case   default: hayatarReformed
#                (the KeyboardKit keyboard reads arm_spellcheck_dict for that one)
#
# Prints one tab-separated row per keyboard and setting and keeps it in
# tool/benchmark/results/extension/<time>.tsv. CPU per key is the process's CPU time while typing, less
# what it uses idle over the same time, divided by the keys. Every scripted touch also makes the extension
# describe its screen to the script, which costs about 2.4 s of CPU the first time; thirty touches that press
# nothing absorb that before the typing starts, and their CPU is reported as script_warm_up_cpu_ms. The run leaves suggestions switched on.
set -euo pipefail

simulator_name="${1:-iPhone 18 Pro}"
project_directory="$(cd "$(dirname "$0")/../../.." && pwd)"
simulator_tools=/mnt/claude-config/skills/ios-simulator/scripts
source "$project_directory/tool/lib/simulator.sh"
staged_simulator_tools="$(stage_simulator_tools)"
results_directory="$project_directory/tool/benchmark/results/extension"
mkdir -p "$results_directory"

ssh -o BatchMode=yes builder "bash -s -- $(printf "%q %q %q %q %q %q %q" \
  "$simulator_name" "${KEYBOARDS:-hayatar rewrite}" "${SUGGESTIONS:-on off}" "$project_directory" "$staged_simulator_tools" "${SKIP_BUILD:-0}" "${DICTIONARY:-hayatarReformed}")" <<'REMOTE' | tee "$results_directory/$(date +%Y%m%d-%H%M%S).tsv"
set -euo pipefail
simulator_name="$1" keyboards="$2" suggestion_settings="$3" project_directory="$4" simulator_tools="$5" skip_build="$6" dictionary="$7"
source "$project_directory/tool/lib/simulator.sh"
cd "$project_directory"
state_id=autocapitalization.noneEmpty
text="բարի լույս հայաստան ինչպես ես այսօր շատ լավ եմ շնորհակալ բառարան գիրք դպրոց ուսուցիչ աշակերտ համալսարան"
console="$(mktemp)"
output_directory="$(mktemp -d)"
trap 'stop_app; rm -rf "$console" "$output_directory" "$simulator_tools"' EXIT

xcrun simctl bootstatus "$simulator_name" -b >/dev/null
if [ "$skip_build" != 1 ]; then
  build_arguments=(-project hayatar.xcodeproj -scheme hayatar -configuration Release -destination "platform=iOS Simulator,name=$simulator_name")
  xcodebuild "${build_arguments[@]}" COMPILER_INDEX_STORE_ENABLE=NO build | grep -E "error:|BUILD (SUCCEEDED|FAILED)" >&2
  products_directory="$(xcodebuild "${build_arguments[@]}" -showBuildSettings 2>/dev/null | awk -F' = ' '/^ *BUILT_PRODUCTS_DIR /{print $2; exit}')"
  xcrun simctl install "$simulator_name" "$products_directory/hayatar.app"
fi
drawn_keys_file="$(xcrun simctl get_app_container "$simulator_name" "$bundle_identifier" groups | cut -f2 | head -1)/drawn-keys.tsv"

launch_with() {
  stop_app
  : > "$console"
  rm -f "$drawn_keys_file"
  xcrun simctl launch --console "$simulator_name" "$bundle_identifier" -inputStateCaptureKeyboard "$keyboard_language" \
    -inputStateCaptureOnly "$state_id" -inputStateCaptureSuggestions "$1" -inputStateCaptureDictionary "$dictionary" > "$console" 2>&1 < /dev/null &
  local waited=0
  until grep -q $'^CAPTURE\tready\t'"$state_id"$'\t' "$console"; do
    sleep 1; waited=$((waited + 1))
    [ "$waited" -lt 40 ] || { echo "$state_id never became ready" >&2; exit 1; }
  done
}
cpu_seconds() { ps -o cputime= -p "$1" | awk -F'[:.]' '{ seconds = 0; for (i = 1; i < NF; i++) seconds = seconds * 60 + $i; printf "%.2f", seconds + $NF / 100 }'; }
footprint_megabytes() { footprint "$1" | awk '/Footprint:/ { for (i = 1; i <= NF; i++) if ($i == "Footprint:") { value = $(i + 1); unit = $(i + 2) } } END { printf "%.1f", (unit == "KB" ? value / 1024 : value) }'; }

steps=()
key_count=0
for word in $text; do
  [ "${#steps[@]}" = 0 ] || { steps+=("tap:space"); key_count=$((key_count + 1)); }
  steps+=("type:$word")
  key_count=$((key_count + $(printf '%s' "$word" | perl -CS -ne 'print length')))
done

script_only_steps=()
for _ in $(seq 30); do script_only_steps+=("wait:0.1"); done

printf 'keyboard\tsuggestions\tkeys\tcpu_ms_per_key\tscript_warm_up_cpu_ms\tidle_cpu_ms_per_second\ttyping_seconds\tmemory_first_show_mb\tmemory_after_typing_mb\ttyped_text_ok\n'
for keyboard in $keyboards; do
  select_keyboard "$keyboard"
  case "$keyboard" in hayatar) extension=Armenian ;; rewrite) extension=HayatarKeyboard ;; *) echo "not an extension: $keyboard" >&2; exit 1 ;; esac
  for suggestions in $suggestion_settings; do
    # A first launch stores the setting; the extension is then started afresh so that it reads it.
    launch_with "$suggestions"
    pkill -f "PlugIns/$extension.appex/" || true
    launch_with "$suggestions"
    sleep 3
    process="$(pgrep -f "PlugIns/$extension.appex/" | head -1)"
    [ -n "$process" ] || { echo "$extension is not running" >&2; exit 1; }
    memory_first_show="$(footprint_megabytes "$process")"
    idle_start="$(cpu_seconds "$process")"
    sleep 20
    idle_end="$(cpu_seconds "$process")"
    script_start_time="$(date +%s)"
    perl "$simulator_tools/keyboard_driver.pl" --drawn-keys "$drawn_keys_file" "$simulator_name" "$output_directory" "${script_only_steps[@]}" < /dev/null > /dev/null
    script_seconds=$(( $(date +%s) - script_start_time ))
    typing_start_cpu="$(cpu_seconds "$process")"
    typing_start_time="$(date +%s)"
    typed="$(perl "$simulator_tools/keyboard_driver.pl" --drawn-keys "$drawn_keys_file" "$simulator_name" "$output_directory" "${steps[@]}" < /dev/null | tail -1 | cut -f4)"
    typing_end_cpu="$(cpu_seconds "$process")"
    typing_seconds=$(( $(date +%s) - typing_start_time ))
    memory_after="$(footprint_megabytes "$process")"
    typed_as_expected=yes
    [[ "$text" == "${typed%...}"* ]] || typed_as_expected="no: $typed"
    awk -v keyboard="$keyboard_name" -v suggestions="$suggestions" -v keys="$key_count" -v idle_start="$idle_start" \
      -v idle_end="$idle_end" -v script_seconds="$script_seconds" -v start="$typing_start_cpu" -v end="$typing_end_cpu" -v seconds="$typing_seconds" -v first="$memory_first_show" \
      -v after="$memory_after" -v ok="$typed_as_expected" 'BEGIN {
        idle_per_second = (idle_end - idle_start) / 20
        printf "%s\t%s\t%d\t%.1f\t%.0f\t%.1f\t%d\t%s\t%s\t%s\n", keyboard, suggestions, keys,
          (end - start - idle_per_second * seconds) * 1000 / keys,
          (start - idle_end - idle_per_second * script_seconds) * 1000,
          idle_per_second * 1000, seconds, first, after, ok }'
  done
done
launch_with on
REMOTE
