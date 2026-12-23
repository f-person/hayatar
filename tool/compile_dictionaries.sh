#!/bin/bash
# Compiles the three Hunspell dictionaries into fastspell's format for the rewritten keyboard, on the builder.
# Run again after a dictionary or fastspell's file format changes; the results are checked in.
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
  "$work/fastspell-compile" "Armenian/Dictionaries/$name/$name.aff" "Armenian/Dictionaries/$name/$name.dic" "$work/$name.fspl"
  cp "$work/$name.fspl" "HayatarKeyboard/Dictionaries/$name.fspl"
done
ls -l HayatarKeyboard/Dictionaries
REMOTE
