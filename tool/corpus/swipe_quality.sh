#!/usr/bin/env bash
# Measures the swipe recogniser on made-up paths for the most used words (fastspell/tools/swipe_quality.cpp), on
# the builder. Usage: bash tool/corpus/swipe_quality.sh [words to try] [noise in key pitches] [dictionary name]
# [words.tsv from count_words.py, in the dictionary's spelling]; by default 2000, 0.25, martakert_hyspell and
# misc/corpus/hywiki-words.tsv.
set -euo pipefail
project_dir=$(cd "$(dirname "$0")/../.." && pwd)
words_file="${4:-$project_dir/misc/corpus/hywiki-words.tsv}"
words_file=$(cd "$(dirname "$words_file")" && pwd)/$(basename "$words_file")
ssh builder "bash -s -- $(printf "%q %q %q %q %q %q" "$project_dir" "${1:-2000}" "${2:-0.25}" "${3:-martakert_hyspell}" "$words_file" "${SWIPE_WEIGHTS:-}")" <<'REMOTE'
set -euo pipefail
cd "$1"
SWIPE_WEIGHTS="$6"
tool="$HOME/Library/Caches/fastspell/fastspell-swipe-quality"
mkdir -p "$(dirname "$tool")"
clang++ -std=c++17 -O2 -I fastspell/include fastspell/src/*.cpp fastspell/tools/swipe_quality.cpp -o "$tool"
# REACH, DETOUR, BEND and BONUS in SWIPE_WEIGHTS (as "DETOUR=2 BEND=1") try other weights than the built-in ones.
env ${SWIPE_WEIGHTS:-} "$tool" "HayatarKeyboard/Dictionaries/$4.fspl" "$5" "$2" "$3"
REMOTE
