#!/usr/bin/env bash
# Reports how much of a counted text each compiled dictionary knows, on the macOS builder.
# Usage: bash tool/corpus/report_coverage.sh <words.tsv from count_words.py> [how many unknown words to list]
#        [dictionary name]...
# For each named dictionary of HayatarKeyboard/Dictionaries (all of them by default): the share of the text's words
# (by use and by distinct word) it accepts, and the most used words it rejects. Writes <words>-<dictionary>-known.tsv
# and -unknown.tsv (word, count) beside the input.
set -euo pipefail
project_dir=$(cd "$(dirname "$0")/../.." && pwd)
words_file=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
ssh builder "bash -s -- $(printf '%q ' "$project_dir" "$words_file" "${2:-20}" "${@:3}")" <<'REMOTE'
set -euo pipefail
cd "$1"
words_file="$2" listed="$3"
shift 3
tool="$HOME/Library/Caches/fastspell/fastspell-check"
mkdir -p "$(dirname "$tool")"
clang++ -std=c++17 -O2 -I fastspell/include fastspell/src/*.cpp fastspell/tools/check.cpp -o "$tool"
[ $# -gt 0 ] || set -- $(cd HayatarKeyboard/Dictionaries && ls *.fspl | sed 's/\.fspl$//')
for name in "$@"; do
  dictionary="HayatarKeyboard/Dictionaries/$name.fspl"
  prefix="${words_file%.tsv}-$name"
  "$tool" "$dictionary" < "$words_file" | awk -F'\t' -v known="$prefix-known.tsv" -v unknown="$prefix-unknown.tsv" -v name="$name" '
    { uses[$1] += $3; distinct[$1]++; print $2 "\t" $3 > ($1 == 1 ? known : unknown) }
    END {
      total_uses = uses[0] + uses[1]; total_distinct = distinct[0] + distinct[1]
      printf "== %s\n", name
      printf "known:   %9d distinct words (%.1f%%), %11d uses (%.2f%% of the text)\n", distinct[1], 100 * distinct[1] / total_distinct, uses[1], 100 * uses[1] / total_uses
      printf "unknown: %9d distinct words (%.1f%%), %11d uses (%.2f%% of the text)\n", distinct[0], 100 * distinct[0] / total_distinct, uses[0], 100 * uses[0] / total_uses
    }'
  echo "most used unknown words:"
  head -n "$listed" "$prefix-unknown.tsv" | awk -F'\t' '{ printf "  %-22s %d\n", $1, $2 }'
done
REMOTE
