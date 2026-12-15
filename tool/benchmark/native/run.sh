#!/usr/bin/env bash
# Builds the native benchmark against the vendored Hunspell sources and runs every measurement:
# dictionary load, reload cycles, per-prefix lookups, typos, text replay (typing and picking), CPU sample.
# Needs a Mac with the Xcode command line tools. From the VM: ssh builder 'bash <this file>'.
# Results: tool/benchmark/results/native/*.csv, summarised by native/summarise.sh.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
repository="$(cd "$here/../../.." && pwd)"
hunspell="$repository/Armenian/Hunspell"
dictionaries="$repository/Armenian/Dictionaries"
texts="$here/../texts"
results="$here/../results/native"
maximum_rank="${MAXIMUM_RANK:-6}"
build="$(mktemp -d)"
mkdir -p "$results"
rm -f "$results"/*.csv "$results"/*.txt

sources=(affentry affixmgr csutil dictmgr filemgr hashmgr hunspell hunzip phonet replist suggestmgr)
for optimisation in Os O0; do
  objects=()
  for source in "${sources[@]}" bench; do
    input="$hunspell/$source.mm"
    [ "$source" = bench ] && input="$here/bench.mm"
    clang++ -x objective-c++ -std=gnu++20 -"$optimisation" -g -w -I "$hunspell" -c "$input" -o "$build/$source.$optimisation.o"
    objects+=("$build/$source.$optimisation.o")
  done
  clang++ "${objects[@]}" -o "$build/bench-$optimisation"
done

for name in arm_spellcheck_dict martakert_hyspell wooorm_hyw; do
  affix="$dictionaries/$name/$name.aff"; dictionary="$dictionaries/$name/$name.dic"
  for repetition in 1 2 3 4 5 6 7; do
    "$build/bench-Os" load "$name" "$affix" "$dictionary" >> "$results/load.csv"
    "$build/bench-O0" load "$name-O0" "$affix" "$dictionary" >> "$results/load.csv"
  done
  "$build/bench-Os" reload "$name" "$affix" "$dictionary" 20 >> "$results/reload.csv"
  "$build/bench-Os" typing "$name" "$affix" "$dictionary" 200 >> "$results/typing.csv" 2>> "$results/footprint.csv"
  "$build/bench-O0" typing "$name" "$affix" "$dictionary" 60 >> "$results/typing-O0.csv" 2>/dev/null
  "$build/bench-Os" typos "$name" "$affix" "$dictionary" 200 >> "$results/typos.csv"
  for text in "$texts"/*.txt; do
    for repetition in 1 2 3; do
      "$build/bench-Os" text "$name" "$affix" "$dictionary" "$text" type "$maximum_rank" >> "$results/text.csv" 2>> "$results/text-summary.csv"
    done
    "$build/bench-Os" text "$name" "$affix" "$dictionary" "$text" pick "$maximum_rank" >> "$results/text.csv" 2>> "$results/text-summary.csv"
    "$build/bench-O0" text "$name-O0" "$affix" "$dictionary" "$text" type "$maximum_rank" >> "$results/text-O0.csv" 2>/dev/null
  done
  "$build/bench-Os" spin "$name" "$affix" "$dictionary" 12 2> "$results/spin-$name.txt" &
  spinner=$!
  sleep 1
  sample "$spinner" 8 -file "$results/sample-$name.txt" > /dev/null 2>&1 || true
  wait "$spinner"
done
rm -rf "$build"
bash "$here/summarise.sh"
