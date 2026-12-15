#!/usr/bin/env bash
# Measures what Hunspell's whole-dictionary similarity scan costs and what it contributes, by replaying the
# texts with the stock dictionaries and with MAXNGRAMSUGS 0 (the documented .aff switch that turns it off).
# Run on a Mac. Prints one line per dictionary, setting and mode.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
repository="$(cd "$here/../../.." && pwd)"
hunspell="$repository/Armenian/Hunspell"
build="$(mktemp -d)"; trap 'rm -rf "$build"' EXIT
objects=()
for source in affentry affixmgr csutil dictmgr filemgr hashmgr hunspell hunzip phonet replist suggestmgr bench; do
  input="$hunspell/$source.mm"; [ "$source" = bench ] && input="$here/bench.mm"
  clang++ -x objective-c++ -std=gnu++20 -Os -w -I "$hunspell" -c "$input" -o "$build/$source.o"
  objects+=("$build/$source.o")
done
clang++ "${objects[@]}" -o "$build/bench"
for name in arm_spellcheck_dict martakert_hyspell wooorm_hyw; do
  folder="$repository/Armenian/Dictionaries/$name"
  cp "$folder/$name.aff" "$build/stock.aff"
  { cat "$folder/$name.aff"; printf '\nMAXNGRAMSUGS 0\n'; } > "$build/noscan.aff"
  for setting in stock noscan; do for mode in type pick; do for text in "$here"/../texts/*.txt; do
    "$build/bench" text "$name" "$build/$setting.aff" "$folder/$name.dic" "$text" "$mode" 6 2>/dev/null \
      | awk -F, '$5>0{print $8, $7, $9, $10}' | sort -n \
      | awk -v label="$name $setting $mode" '{v[NR]=$1; s+=$1; if($2==0)empty++; if($3>=1&&$3<=6)hit++; picks+=$4} END{printf "%-34s lookups=%d mean=%.2f p50=%.2f p95=%.2f max=%.2f ms  no_suggestions=%.0f%%  intended_in_first_6=%.1f%%  picks=%d\n", label, NR, s/NR, v[int((NR+1)/2)], v[int(NR*.95)], v[NR], 100*empty/NR, 100*hit/NR, picks}'
  done; done; done
  for setting in stock noscan; do
    "$build/bench" corrections "$name" "$build/$setting.aff" "$folder/$name.dic" 1000 \
      | awk -F, -v label="$name $setting" '{n[$3]++; if($5>=1&&$5<=6)hit[$3]++; if($4==0)none[$3]++} END{for(k=1;k<=2;k++)printf "%-34s wrong letters=%d  misspelled words=%d  intended word in first 6=%.1f%%  no suggestions=%.1f%%\n", label, k, n[k], 100*hit[k]/n[k], 100*none[k]/n[k]}'
  done
done
