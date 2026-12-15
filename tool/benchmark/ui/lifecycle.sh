#!/usr/bin/env bash
# Measures the real keyboard extension process across launches and hide/show cycles. No UI test involved:
# a host app asks iOS for the Armenian keyboard and shows and hides it itself.
# Run on a Mac with Xcode (from the VM: ssh builder 'bash <this file>').
#
# Settings (environment variables, all optional):
#   UDID, DICTIONARY, SUGGESTIONS, CONFIGURATION, DERIVED   as in run.sh
#   CYCLES           hide/show cycles                       default: 20
#   VARIANT          stock | noemoji (KeyboardKit without its hidden emoji keyboard)   default: stock
#   SKIP_APP_BUILD   1 = use the hayatar build already installed
#   SAMPLE_LAUNCH    1 = take a CPU sample of the cold start  default: 0
# The Armenian keyboard must be enabled in the simulator. Results: ../results/lifecycle/<run name>/
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
repository="$(cd "$here/../../.." && pwd)"
udid="${UDID:-$(xcrun simctl list devices booted | sed -n 's/.*(\([0-9A-F-]\{36\}\)) (Booted).*/\1/p' | head -1)}"
[ -n "$udid" ] || { echo "no booted simulator; boot one or set UDID" >&2; exit 1; }
dictionary="${DICTIONARY:-armenianSpellCheckDictionary}"
suggestions="${SUGGESTIONS:-true}"
configuration="${CONFIGURATION:-Release}"
variant="${VARIANT:-stock}"
derived="${DERIVED:-$HOME/Library/Caches/hayatar-benchmark}"
app_derived="$derived/app-$variant"
cycles="${CYCLES:-20}"
results="$here/../results/lifecycle/$(date +%Y%m%d-%H%M%S)-$dictionary-$configuration-suggestions-$suggestions-$variant"
mkdir -p "$results"

if [ "${SKIP_APP_BUILD:-0}" != 1 ]; then
  if [ "$variant" = noemoji ]; then
    xcodebuild -resolvePackageDependencies -project "$repository/hayatar.xcodeproj" -scheme hayatar -derivedDataPath "$app_derived" > "$results/resolve.log" 2>&1
    keyboard_view="$app_derived/SourcePackages/checkouts/KeyboardKit/Sources/KeyboardKit/System/SystemKeyboard.swift"
    chmod u+w "$keyboard_view"
    perl -0pi -e 's/        \.overlay\(emojiKeyboard, alignment: \.bottom\)\n//' "$keyboard_view"
    ! grep -q "overlay(emojiKeyboard" "$keyboard_view" || { echo "emoji patch did not apply" >&2; exit 1; }
  fi
  xcodebuild -project "$repository/hayatar.xcodeproj" -scheme hayatar -configuration "$configuration" ONLY_ACTIVE_ARCH=YES \
    -destination "id=$udid" -derivedDataPath "$app_derived" build > "$results/app-build.log" 2>&1 || { grep 'error: ' "$results/app-build.log" | head; exit 1; }
  xcrun simctl install "$udid" "$app_derived/Build/Products/$configuration-iphonesimulator/hayatar.app"
fi
xcodebuild -project "$here/KeyboardBench.xcodeproj" -target BenchHost -configuration Release -sdk iphonesimulator ONLY_ACTIVE_ARCH=YES ARCHS=arm64 \
  SYMROOT="$derived/benchhost" OBJROOT="$derived/benchhost-obj" build > "$results/host-build.log" 2>&1 || { grep 'error: ' "$results/host-build.log" | head; exit 1; }
xcrun simctl install "$udid" "$derived/benchhost/Release-iphonesimulator/BenchHost.app"

preferences="$(ls "$HOME/Library/Developer/CoreSimulator/Devices/$udid/data/Containers/Shared/AppGroup"/*/Library/Preferences/group.dev.fperson.hayatar.shareddefaults.plist | head -1)"
domain="${preferences%.plist}"
xcrun simctl spawn "$udid" defaults write "$domain" spellCheckDictionary -string "$dictionary"
xcrun simctl spawn "$udid" defaults write "$domain" enableSuggestions -bool "$suggestions"

extension_pid() { pgrep -f "Devices/$udid/.*Armenian.appex/Armenian" | head -1 || true; }
xcrun simctl terminate "$udid" example.keyboardbench.host 2>/dev/null || true
old="$(extension_pid)"; [ -z "$old" ] || kill "$old" 2>/dev/null || true
sleep 2

xcrun simctl spawn "$udid" log stream --style compact --level info --predicate 'process == "Armenian"' > "$results/extension.log" 2>/dev/null &
log_stream=$!
trap 'kill "$log_stream" 2>/dev/null || true; xcrun simctl terminate "$udid" example.keyboardbench.host >/dev/null 2>&1 || true' EXIT
sleep 2
if [ "${SAMPLE_LAUNCH:-0}" = 1 ]; then
  (
    tries=0
    until pid="$(extension_pid)"; [ -n "$pid" ]; do tries=$((tries + 1)); [ "$tries" -lt 600 ] || exit 0; sleep 0.02; done
    sample "$pid" 4 1 -file "$results/launch-sample.txt" > /dev/null 2>&1 || true
  ) &
fi
SIMCTL_CHILD_BENCH_CYCLES="$cycles" xcrun simctl launch --console "$udid" example.keyboardbench.host > "$results/host.log" 2>&1 &

echo "epoch,pid,footprint_mb" > "$results/memory.csv"
end=$(( $(date +%s) + cycles * 6 + 12 ))
while [ "$(date +%s)" -lt "$end" ]; do
  pid="$(extension_pid)"
  [ -z "$pid" ] || echo "$(date +%s),$pid,$(footprint "$pid" 2>/dev/null | sed -n 's/.*Footprint: \([0-9.]*\) MB.*/\1/p' | head -1)" >> "$results/memory.csv"
  sleep 1
done
xcrun simctl io "$udid" screenshot "$results/screen.png" > /dev/null 2>&1 || true
pid="$(extension_pid)"
if [ -n "$pid" ]; then
  ps -o lstart=,cputime= -p "$pid" > "$results/ps.txt" || true
  footprint "$pid" > "$results/footprint.txt" 2>&1 || true
  heap -s "$pid" > "$results/heap.txt" 2>&1 || true
  leaks "$pid" > "$results/leaks.txt" 2>&1 || true
fi
echo "run: $(basename "$results")"
echo "keyboard requests: $(grep -c '^HOST,request' "$results/host.log" 2>/dev/null || true), controllers created: $(grep -c '++ Init defaults' "$results/extension.log" || true), dictionary loads: $(grep -c 'Language updated to' "$results/extension.log" || true), controllers freed: $(grep -c -- '---- KeyboardViewController' "$results/extension.log" || true)"
awk -F, 'NR>1&&$3!=""{n++; p[$2]=1; if(n==1)first=$3; if($3>max)max=$3; last=$3} END{for(k in p)c++; printf "extension memory: first %s MB, peak %s MB, last %s MB, processes seen %d, samples %d\n", first, max, last, c, n}' "$results/memory.csv"
grep -h 'leaks for' "$results/leaks.txt" 2>/dev/null | head -1 || true
