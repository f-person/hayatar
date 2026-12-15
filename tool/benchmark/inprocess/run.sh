#!/usr/bin/env bash
# Runs the keyboard's real code (controller, KeyboardKit, SwiftUI view, Hunspell, dictionaries) inside a
# small host app in the iOS Simulator and types a text through it at a fixed pace. Needs no test runner.
# Run on a Mac with Xcode (from the VM: ssh builder 'bash <this file>').
#
# Settings (environment variables, all optional):
#   UDID             simulator to use                         default: the first booted one
#   MODE             type | pick (take words from the bar)    default: type
#   TEXT             text file to type                        default: ../texts/armenian-language.txt
#   MAX_CHARACTERS   stop after this many characters          default: 0 (whole text)
#   INTERVAL_MS      pause between key presses                default: 150
#   MAX_RANK         pick a word only among the first N       default: 6
#   RESHOWS          hide/show cycles before typing           default: 5
#   SAMPLE           0 = do not attach the CPU sampler        default: 1
#   DICTIONARY       armenianSpellCheckDictionary | martakertHyspell | wooormHyw
#   SUGGESTIONS      true | false                             default: true
#   MEMORY_PROBE     1 = inspect memory before and after typing (footprint, vmmap, heap, leaks);
#                    pauses typing, so do not compare its timings   default: 0
#   LAYOUT           phonetic | western | typewriter          default: phonetic
#   CONFIGURATION    Release | Debug                          default: Release
#   DERIVED          build folder, kept between runs          default: ~/Library/Caches/hayatar-benchmark
# Results: ../results/inprocess/<run name>/ (bench.csv, sample.txt, summary.txt)
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
udid="${UDID:-$(xcrun simctl list devices booted | sed -n 's/.*(\([0-9A-F-]\{36\}\)) (Booted).*/\1/p' | head -1)}"
[ -n "$udid" ] || { echo "no booted simulator; boot one or set UDID" >&2; exit 1; }
mode="${MODE:-type}"
text="${TEXT:-$here/../texts/armenian-language.txt}"
dictionary="${DICTIONARY:-armenianSpellCheckDictionary}"
suggestions="${SUGGESTIONS:-true}"
configuration="${CONFIGURATION:-Release}"
derived="${DERIVED:-$HOME/Library/Caches/hayatar-benchmark}"
bundle=example.keyboardbench.inprocess
run_name="$(date +%Y%m%d-%H%M%S)-$mode-$dictionary-$configuration-${INTERVAL_MS:-150}ms"
[ "$suggestions" = true ] || run_name="$run_name-nosuggestions"
results="$here/../results/inprocess/$run_name"
mkdir -p "$results"

xcodebuild -project "$here/InProcessBench.xcodeproj" -scheme Harness -configuration "$configuration" \
  -destination "id=$udid" -derivedDataPath "$derived/inprocess" ONLY_ACTIVE_ARCH=YES build > "$results/build.log" 2>&1 \
  || { grep -E 'error: ' "$results/build.log" | head -20; exit 1; }
xcrun simctl install "$udid" "$derived/inprocess/Build/Products/$configuration-iphonesimulator/Harness.app"
# The app reads the text from its own container: a simulator app blocks on files outside the Mac's local disk.
container="$(xcrun simctl get_app_container "$udid" "$bundle" data)"
mkdir -p "$container/Documents"
cp "$text" "$container/Documents/bench-text.txt"

(
  [ "${SAMPLE:-1}" = 1 ] || exit 0
  waited=0
  until grep -q "^BENCH,show,first" "$results/output.log" 2>/dev/null; do sleep 1; waited=$((waited + 1)); [ "$waited" -lt 60 ] || exit 0; done
  sleep "$(( ${RESHOWS:-5} * 4 + 6 ))"
  pid="$(pgrep -f "Devices/$udid/.*Harness.app/Harness" | head -1 || true)"
  [ -z "$pid" ] || sample "$pid" 10 -file "$results/sample.txt" > /dev/null 2>&1 || true
) &
sampler=$!

hold_seconds=0
if [ "${MEMORY_PROBE:-0}" = 1 ]; then hold_seconds=45; fi
(
  [ "$hold_seconds" != 0 ] || exit 0
  for moment in before_typing after_typing; do
    waited=0
    until grep -q "^BENCH,hold,$moment" "$results/output.log" 2>/dev/null; do sleep 1; waited=$((waited + 1)); [ "$waited" -lt 600 ] || exit 0; done
    sleep 3
    pid="$(pgrep -f "Devices/$udid/.*Harness.app/Harness" | head -1 || true)"
    [ -n "$pid" ] || exit 0
    footprint "$pid" > "$results/footprint-$moment.txt" 2>&1 || true
    vmmap --summary "$pid" > "$results/vmmap-$moment.txt" 2>&1 || true
    heap -s "$pid" > "$results/heap-$moment.txt" 2>&1 || true
    [ "$moment" = before_typing ] || leaks "$pid" > "$results/leaks-$moment.txt" 2>&1 || true
  done
) &
prober=$!
trap 'kill "$sampler" "$prober" 2>/dev/null || true' EXIT

SIMCTL_CHILD_BENCH_TEXT="$container/Documents/bench-text.txt" SIMCTL_CHILD_BENCH_MODE="$mode" SIMCTL_CHILD_BENCH_DICTIONARY="$dictionary" \
SIMCTL_CHILD_BENCH_SUGGESTIONS="$suggestions" SIMCTL_CHILD_BENCH_LAYOUT="${LAYOUT:-phonetic}" \
SIMCTL_CHILD_BENCH_MAX_CHARACTERS="${MAX_CHARACTERS:-0}" SIMCTL_CHILD_BENCH_INTERVAL_MS="${INTERVAL_MS:-150}" \
SIMCTL_CHILD_BENCH_MAX_RANK="${MAX_RANK:-6}" SIMCTL_CHILD_BENCH_RESHOWS="${RESHOWS:-5}" \
SIMCTL_CHILD_BENCH_HOLD_SECONDS="$hold_seconds" \
xcrun simctl launch --console --terminate-running-process "$udid" "$bundle" > "$results/output.log" 2>&1 || true

wait "$sampler" 2>/dev/null || true
grep '^BENCH,' "$results/output.log" > "$results/bench.csv" || true
{
  echo "run: $run_name"
  sed 's/^BENCH,//' "$results/bench.csv" | tr ',' ' ' | sed 's/^/  /'
  if [ -s "$results/sample.txt" ]; then
    echo "heaviest functions in a 10 s CPU sample taken while typing:"
    awk '/Sort by top of stack/,/^$/' "$results/sample.txt" | grep -v 'libsystem_kernel\|libsystem_pthread\|Sort by' | head -14 | cut -c1-120
  fi
} | tee "$results/summary.txt"
grep -q '^BENCH,done' "$results/bench.csv" || { echo "the run did not finish; see $results/output.log" >&2; exit 1; }
