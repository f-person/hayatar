#!/usr/bin/env bash
# Types a text on the real Armenian keyboard in the iOS Simulator and records what the keyboard
# extension costs while doing it. Run on a Mac with Xcode (from the VM: ssh builder 'bash <this file>').
#
# Settings (environment variables, all optional):
#   UDID             simulator to use                      default: the first booted one
#   MODE             type | pick (take words from the bar) default: type
#   TEXT             text file to type                     default: ../texts/armenian-language.txt
#   MAX_CHARACTERS   stop after this many characters       default: 0 (whole text)
#   DICTIONARY       armenianSpellCheckDictionary | martakertHyspell | wooormHyw
#   SUGGESTIONS      true | false                          default: true
#   LAYOUT           phonetic | western | typewriter       default: phonetic
#   CONFIGURATION    Release | Debug build of hayatar      default: Release
#   SKIP_APP_BUILD   1 = use the hayatar build already installed
#   DERIVED          build folder, kept between runs      default: ~/Library/Caches/hayatar-benchmark
#
# The simulator must already have the Armenian keyboard enabled with Full Access
# (Settings > General > Keyboard > Keyboards). Results: ../results/ui/<run name>/
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
repository="$(cd "$here/../../.." && pwd)"
udid="${UDID:-$(xcrun simctl list devices booted | sed -n 's/.*(\([0-9A-F-]\{36\}\)) (Booted).*/\1/p' | head -1)}"
[ -n "$udid" ] || { echo "no booted simulator; boot one or set UDID" >&2; exit 1; }
mode="${MODE:-type}"
text="${TEXT:-$here/../texts/armenian-language.txt}"
dictionary="${DICTIONARY:-armenianSpellCheckDictionary}"
suggestions="${SUGGESTIONS:-true}"
layout="${LAYOUT:-phonetic}"
configuration="${CONFIGURATION:-Release}"
run_name="$(date +%Y%m%d-%H%M%S)-$mode-$dictionary-$configuration"
[ "$suggestions" = true ] || run_name="$run_name-nosuggestions"
results="$here/../results/ui/$run_name"
derived="${DERIVED:-$HOME/Library/Caches/hayatar-benchmark}"
mkdir -p "$results" "$derived"

if [ "${SKIP_APP_BUILD:-0}" != 1 ]; then
  xcodebuild -project "$repository/hayatar.xcodeproj" -scheme hayatar -configuration "$configuration" \
    -destination "id=$udid" -derivedDataPath "$derived/app" build > "$results/app-build.log" 2>&1 \
    || { tail -30 "$results/app-build.log"; exit 1; }
  xcrun simctl install "$udid" "$derived/app/Build/Products/$configuration-iphonesimulator/hayatar.app"
fi

preferences="$(ls "$HOME/Library/Developer/CoreSimulator/Devices/$udid/data/Containers/Shared/AppGroup"/*/Library/Preferences/group.dev.fperson.hayatar.shareddefaults.plist 2>/dev/null | head -1 || true)"
[ -n "$preferences" ] || { echo "hayatar's shared preferences were not found: open the Hayatar app once in this simulator" >&2; exit 1; }
domain="${preferences%.plist}"
xcrun simctl spawn "$udid" defaults write "$domain" spellCheckDictionary -string "$dictionary"
xcrun simctl spawn "$udid" defaults write "$domain" enableSuggestions -bool "$suggestions"
xcrun simctl spawn "$udid" defaults write "$domain" layout -string "$layout"

extension_pid() { pgrep -f "Devices/$udid/.*HayatarKeyboard.appex/HayatarKeyboard" | head -1 || true; }
previous="$(extension_pid)"
[ -z "$previous" ] || kill "$previous" 2>/dev/null || true

xcrun simctl spawn "$udid" log stream --style compact --level info --predicate 'process == "HayatarKeyboard"' > "$results/extension.log" 2>/dev/null &
log_stream=$!

(
  echo "epoch,pid,footprint_mb,rss_kb,cpu_time" > "$results/resources.csv"
  while true; do
    pid="$(extension_pid)"
    if [ -n "$pid" ]; then
      megabytes="$(footprint "$pid" 2>/dev/null | sed -n 's/.*Footprint: \([0-9.]*\) \([KMG]\)B.*/\1 \2/p' | awk '{v=$1; if($2=="K")v/=1024; if($2=="G")v*=1024; printf "%.1f", v}')"
      usage="$(ps -o rss=,cputime= -p "$pid" 2>/dev/null | awk '{print $1","$2}')"
      [ -z "$usage" ] || echo "$(date +%s),$pid,$megabytes,$usage" >> "$results/resources.csv"
    fi
    sleep 1
  done
) &
poller=$!

(
  while [ "$(grep -c '^BENCH,key' "$results/test.log" 2>/dev/null || true)" -lt 25 ]; do sleep 2; done
  pid="$(extension_pid)"
  [ -z "$pid" ] || sample "$pid" 10 -file "$results/sample.txt" > /dev/null 2>&1 || true
) &
sampler=$!

stop_helpers() { kill "$log_stream" "$poller" "$sampler" 2>/dev/null || true; }
trap stop_helpers EXIT

set +e
TEST_RUNNER_BENCH_TEXT="$text" TEST_RUNNER_BENCH_MODE="$mode" TEST_RUNNER_BENCH_LAYOUT="$layout" \
TEST_RUNNER_BENCH_MAX_CHARACTERS="${MAX_CHARACTERS:-0}" \
xcodebuild test -project "$here/KeyboardBench.xcodeproj" -scheme KeyboardBench -destination "id=$udid" \
  -derivedDataPath "$derived/bench" > "$results/test.log" 2>&1
test_status=$?
set -e
sleep 2
stop_helpers
grep '^BENCH,' "$results/test.log" > "$results/bench.csv" || true
[ "$test_status" = 0 ] || { echo "the UI test failed; last lines of $results/test.log:"; grep -E 'error:|XCTAssert|failed' "$results/test.log" | tail -15; }
perl "$here/summarise.pl" "$results" | tee "$results/summary.txt"
