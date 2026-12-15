#!/usr/bin/env bash
# Prints the tables for the last native benchmark run.
set -euo pipefail
results="$(cd "$(dirname "$0")/../results/native" && pwd)"
percentiles() { sort -n | awk '{v[NR]=$1; s+=$1} END{if(NR==0){print "n=0";exit} printf "n=%d mean=%.2f p50=%.2f p90=%.2f p95=%.2f p99=%.2f max=%.2f", NR, s/NR, v[int((NR+1)*.5)], v[int(NR*.9)], v[int(NR*.95)], v[int(NR*.99)], v[NR]}'; }
dictionaries="arm_spellcheck_dict martakert_hyspell wooorm_hyw"

echo "== dictionary load: milliseconds, footprint MB before -> after (7 fresh processes each)"
for name in $dictionaries; do for variant in "$name" "$name-O0"; do
  printf '%-26s ' "$variant"; grep "^load,$variant," "$results/load.csv" | awk -F, '{print $3}' | percentiles
  grep "^load,$variant," "$results/load.csv" | tail -1 | awk -F, '{printf "  footprint %.2f -> %.2f\n", $4, $5}'
done; done

echo "== text replay, lookups per keystroke in milliseconds (optimised build; type = 3 repetitions)"
for name in $dictionaries; do for mode in type pick; do
  printf '%-20s %-5s ' "$name" "$mode"; grep "^text,$name,$mode," "$results/text.csv" | awk -F, '$5>0{print $8}' | percentiles; echo
done; done
echo "== text replay, unoptimised build (what a Debug build on the simulator runs)"
for name in $dictionaries; do printf '%-26s ' "$name-O0"; grep "^text,$name-O0,type," "$results/text-O0.csv" | awk -F, '$5>0{print $8}' | percentiles; echo; done

echo "== text replay, share of lookups slower than one frame (16.7 ms), 50 ms, 100 ms"
for name in $dictionaries; do grep "^text,$name,type," "$results/text.csv" | awk -F, -v name="$name" '$5>0{n++; if($8>16.7)a++; if($8>50)b++; if($8>100)c++} END{printf "%-20s >16.7ms %.1f%%  >50ms %.1f%%  >100ms %.1f%%\n", name, 100*a/n, 100*b/n, 100*c/n}'; done

echo "== text replay summaries (keystrokes, picks, characters saved, total lookup time)"
sort -u -t, -k2,3 "$results/text-summary.csv"

echo "== suggestion quality while typing: how often the intended word is in the first 6, by letters typed"
for name in $dictionaries; do grep "^text,$name,type," "$results/text.csv" | awk -F, -v name="$name" '$5>0{n++; if($9>=1&&$9<=6)hit++; if($9==0)miss++} END{printf "%-20s intended word within first 6: %.1f%% of lookups; absent: %.1f%%\n", name, 100*hit/n/1, 100*miss/n}'; done

echo "== heaviest functions in the CPU sample (default dictionary)"
awk '/Sort by top of stack/,/^$/' "$results/sample-arm_spellcheck_dict.txt" | sed -n '2,9p' | cut -c1-100
