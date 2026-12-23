#!/bin/bash
# Compiles the three Hunspell dictionaries into fastspell's format for the rewritten keyboard, on the builder,
# and hayatar_hy, the two of reformed spelling as one.
# Run again after a dictionary or fastspell's file format changes; the results are checked in.
# A dictionary is compiled with the word counts of misc/corpus/<its text>-words.tsv when that file exists
# (tool/corpus/count_words.py makes it): hywiki for the two of reformed spelling, hywwiki for the classical one.
# Without counts a dictionary still spells and suggests, but cannot rank by use or read a swipe.
set -euo pipefail
project_dir=$(cd "$(dirname "$0")/.." && pwd)
ssh builder "bash -s -- $(printf '%q' "$project_dir")" <<'REMOTE'
set -euo pipefail
cd "$1"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
clang++ -std=c++17 -O2 -I fastspell/include fastspell/src/*.cpp fastspell/tools/compile.cpp -o "$work/fastspell-compile"
mkdir -p HayatarKeyboard/Dictionaries
for folder in Armenian/Dictionaries/*/; do
  name="$(basename "$folder")"
  counts=misc/corpus/hywiki-words.tsv
  [ "$name" != wooorm_hyw ] || counts=misc/corpus/hywwiki-words.tsv
  [ -f "$counts" ] || counts=""
  "$work/fastspell-compile" "Armenian/Dictionaries/$name/$name.aff" "Armenian/Dictionaries/$name/$name.dic" "$work/$name.fspl" $counts
  cp "$work/$name.fspl" "HayatarKeyboard/Dictionaries/$name.fspl"
done
# One dictionary of the two of reformed spelling: each lacks common words the other has (the larger one «չկա»).
counts=misc/corpus/hywiki-words.tsv
[ -f "$counts" ] || counts=""
"$work/fastspell-compile" Armenian/Dictionaries/martakert_hyspell/martakert_hyspell.aff Armenian/Dictionaries/martakert_hyspell/martakert_hyspell.dic \
  "$work/hayatar_hy.fspl" $counts --with Armenian/Dictionaries/arm_spellcheck_dict/arm_spellcheck_dict.aff Armenian/Dictionaries/arm_spellcheck_dict/arm_spellcheck_dict.dic
cp "$work/hayatar_hy.fspl" HayatarKeyboard/Dictionaries/hayatar_hy.fspl
ls -l HayatarKeyboard/Dictionaries
REMOTE
