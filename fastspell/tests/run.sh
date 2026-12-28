#!/usr/bin/env bash
# Builds everything, compiles the three bundled dictionaries, and for each compares fastspell with
# upstream Hunspell: accepted words, speed, memory and suggestions.
# Then runs the fixed suggestion and file checks, a sanitized pass over fastspell's own code, and the swipe checks
# (run_swipe.sh).
#   SAMPLING=1 checks every affix candidate (slow); the default checks every 7th.
#   QUICK=1 skips the word-by-word comparison against the reference.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
out="$(bash "$here/../build.sh" | tail -1)"
text="$here/../../tool/benchmark/texts/armenian-language.txt"
dictionaries="$here/../../dictionaries"
status=0
for name in arm_spellcheck_dict martakert_hyspell wooorm_hyw; do
  arguments=("$dictionaries/$name/$name.aff" "$dictionaries/$name/$name.dic" "$out/$name.fspl")
  echo "== $name"
  "$out/fastspell-compile" "${arguments[@]}"
  [ "${QUICK:-0}" = 1 ] || "$out/differential" "${arguments[@]}" "${SAMPLING:-7}" || status=1
  "$out/benchmark" "${arguments[@]}" "$text"
  "$out/quality" "${arguments[@]}" "$text" || status=1
done

echo "== fixed checks"
scratch="$(mktemp -d)"
"$out/suggestions" "$out/arm_spellcheck_dict.fspl" "$out/wooorm_hyw.fspl" "$scratch" || status=1
echo "== sanitized"
# The reference Hunspell is linked without instrumentation, which confuses the container check.
export ASAN_OPTIONS=detect_container_overflow=0
"$out/suggestions-sanitized" "$out/arm_spellcheck_dict.fspl" "$out/wooorm_hyw.fspl" "$scratch" || status=1
name=arm_spellcheck_dict
"$out/fastspell-compile-sanitized" "$dictionaries/$name/$name.aff" "$dictionaries/$name/$name.dic" "$scratch/sanitized.fspl" || status=1
cmp "$scratch/sanitized.fspl" "$out/$name.fspl" || status=1
"$out/differential-sanitized" "$dictionaries/$name/$name.aff" "$dictionaries/$name/$name.dic" "$out/$name.fspl" 40 | tail -1 || status=1
"$out/quality-sanitized" "$dictionaries/$name/$name.aff" "$dictionaries/$name/$name.dic" "$out/$name.fspl" "$text" > /dev/null || status=1
rm -rf "$scratch"
echo "== swipe"
bash "$here/run_swipe.sh" || status=1
echo "RESULT: $([ $status = 0 ] && echo passed || echo FAILED)"
exit $status
