#!/usr/bin/env bash
# Runs the in-process benchmark over the configurations worth comparing and prints one table.
# Run on a Mac with Xcode (from the VM: ssh builder 'bash <this file>'). Takes about 25 minutes.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
runs=(
  "MODE=type DICTIONARY=armenianSpellCheckDictionary"
  "MODE=pick DICTIONARY=armenianSpellCheckDictionary"
  "MODE=type DICTIONARY=martakertHyspell"
  "MODE=pick DICTIONARY=martakertHyspell"
  "MODE=type DICTIONARY=wooormHyw"
  "MODE=pick DICTIONARY=wooormHyw"
  "MODE=type SUGGESTIONS=false"
  "MODE=type DICTIONARY=armenianSpellCheckDictionary INTERVAL_MS=40"
  "MODE=type DICTIONARY=wooormHyw INTERVAL_MS=40"
)
for settings in "${runs[@]}"; do
  echo "=== $settings"
  env $settings bash "$here/run.sh" > /dev/null 2>&1 || echo "    run failed"
done
bash "$here/table.sh"
