#!/usr/bin/env bash
# Builds fastspell's own code and runs the fixed checks of word-use levels and swipe reading (tests/swipe.cpp),
# once plainly and once with the address and undefined-behaviour sanitizers. macOS; needs no Hunspell.
# The dictionaries read are the ones the keyboard ships: HayatarKeyboard/Dictionaries/martakert_hyspell.fspl
# (compiled with counts) and wooorm_hyw.fspl (compiled without; tool/compile_dictionaries.sh keeps it so).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
out="${FASTSPELL_BUILD:-$HOME/Library/Caches/fastspell}"
dictionaries="$here/../../HayatarKeyboard/Dictionaries"
mkdir -p "$out"
flags=(-std=c++17 -O2 -Wall -Wextra -I "$here/../include")
clang++ "${flags[@]}" "$here"/../src/*.cpp "$here/swipe.cpp" -o "$out/swipe"
clang++ "${flags[@]}" -fsanitize=address,undefined -fno-sanitize-recover=undefined -g "$here"/../src/*.cpp "$here/swipe.cpp" -o "$out/swipe-sanitized"
status=0
"$out/swipe" "$dictionaries/martakert_hyspell.fspl" "$dictionaries/wooorm_hyw.fspl" || status=1
"$out/swipe-sanitized" "$dictionaries/martakert_hyspell.fspl" "$dictionaries/wooorm_hyw.fspl" || status=1
exit $status
