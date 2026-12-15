#!/usr/bin/env bash
# One line per in-process run found in ../results/inprocess (newest last).
set -euo pipefail
results="$(cd "$(dirname "$0")/../results/inprocess" && pwd)"
field() { grep "^BENCH,$2," "$1/bench.csv" 2>/dev/null | tr ',' '\n' | sed -n "s/^$3=//p" | head -1; }
printf '%-64s %5s %5s %6s %8s %8s %8s %8s %7s %7s %6s %6s %7s %s\n' run keys picks cpu/key handle50 handle99 sugg50 sugg99 '>25ms' '>100ms' memKb peak first_ms text
for run in "$results"/*/; do
  run="${run%/}"
  [ -s "$run/bench.csv" ] || continue
  printf '%-64s %5s %5s %6s %8s %8s %8s %8s %7s %7s %6s %6s %7s %s\n' "$(basename "$run")" \
    "$(field "$run" typing key_actions)" "$(field "$run" typing picks)" "$(field "$run" typing cpu_ms_per_key)" \
    "$(field "$run" handling_ms p50)" "$(field "$run" handling_ms p99)" "$(field "$run" suggestion_ms p50)" "$(field "$run" suggestion_ms p99)" \
    "$(field "$run" frames over_25ms)" "$(field "$run" frames over_100ms)" "$(field "$run" memory with_keyboard_mb)" "$(field "$run" memory peak_mb)" \
    "$(grep '^BENCH,show,first' "$run/bench.csv" | tr ',' '\n' | sed -n 's/^visible_ms=//p')" "$(field "$run" text matches)"
done
