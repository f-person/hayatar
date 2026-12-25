#!/bin/bash
# Compiles the Hunspell dictionaries of dictionaries/ into fastspell's format for the keyboard, on the builder: each
# one alone, and the mixes the keyboard offers, with word counts from real text.
# Usage: bash tool/compile_dictionaries.sh [output name]...   (every one below by default; a named one that cannot
# be compiled is an error)
# Run again after a dictionary, its counts or fastspell's file format changes; the results are checked in.
# Counts come from tool/corpus/count_words.py: hywiki for reformed spelling, hywwiki for classical
# (tool/corpus/build_hyw_mix.sh). A dictionary whose counts file is missing is skipped, so a shipped one keeps its
# counts. Without counts a dictionary still spells and suggests, but cannot rank by use or read a swipe.
set -euo pipefail
project_dir=$(cd "$(dirname "$0")/.." && pwd)
ssh builder "bash -s -- $(printf '%q ' "$project_dir" "$@")" <<'REMOTE'
set -euo pipefail
cd "$1"
shift
wanted="$*"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
clang++ -std=c++17 -O2 -I fastspell/include fastspell/src/*.cpp fastspell/tools/compile.cpp -o "$work/fastspell-compile"
mkdir -p HayatarKeyboard/Dictionaries
reformed_counts=misc/corpus/hywiki-words.tsv
classical_counts=misc/hyw-mix/hywwiki-words.tsv

# compile <output name> <counts file, or "" for none> <source dictionary>...: a word any source accepts is accepted.
compile() {
  local output="$1" counts="$2"
  shift 2
  [ -z "$wanted" ] || [[ " $wanted " == *" $output "* ]] || return 0
  if [ -n "$counts" ] && [ ! -f "$counts" ]; then
    echo "skipped $output: no word counts at $counts" >&2
    [ -z "$wanted" ] || exit 1
    return 0
  fi
  local arguments=("dictionaries/$1/$1.aff" "dictionaries/$1/$1.dic" "$work/$output.fspl" ${counts:+"$counts"})
  shift
  local source summary
  for source in "$@"; do arguments+=(--with "dictionaries/$source/$source.aff" "dictionaries/$source/$source.dic"); done
  summary=$("$work/fastspell-compile" "${arguments[@]}")
  echo "$output: $summary"
  cp "$work/$output.fspl" "HayatarKeyboard/Dictionaries/$output.fspl"
}

compile arm_spellcheck_dict "$reformed_counts" arm_spellcheck_dict
compile martakert_hyspell "$reformed_counts" martakert_hyspell
# Stays without counts: fastspell/tests/run_swipe.sh checks a dictionary that cannot read swipes on it.
compile wooorm_hyw "" wooorm_hyw
# Each of the two of reformed spelling lacks common words the other has (the larger one «չկա»).
compile hayatar_hy "$reformed_counts" martakert_hyspell arm_spellcheck_dict
compile hayatar_hyw "$classical_counts" wooorm_hyw
ls -l HayatarKeyboard/Dictionaries
REMOTE
