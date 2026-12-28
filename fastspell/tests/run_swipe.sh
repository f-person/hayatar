#!/usr/bin/env bash
# Builds fastspell's own code and runs the fixed checks of word-use levels and swipe reading (tests/swipe.cpp) and the
# worst cases of swipe reading (tests/swipe_stress.cpp), once plainly and once with the address and undefined-behaviour
# sanitizers. macOS; needs no Hunspell.
# The dictionaries read are the ones the keyboard ships: HayatarKeyboard/Dictionaries/martakert_hyspell.fspl
# (compiled with counts) and wooorm_hyw.fspl (compiled without; tool/compile_dictionaries.sh keeps it so), and the
# default hayatar_hy.fspl for the worst cases.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
out="${FASTSPELL_BUILD:-$HOME/Library/Caches/fastspell}"
dictionaries="$here/../../HayatarKeyboard/Dictionaries"
mkdir -p "$out"
flags=(-std=c++17 -O2 -Wall -Wextra -I "$here/../include")
sanitizer=(-fsanitize=address,undefined -fno-sanitize-recover=undefined -g)
for test in swipe swipe_stress; do
  clang++ "${flags[@]}" "$here"/../src/*.cpp "$here/$test.cpp" -o "$out/$test"
  clang++ "${flags[@]}" "${sanitizer[@]}" "$here"/../src/*.cpp "$here/$test.cpp" -o "$out/$test-sanitized"
done
status=0
"$out/swipe" "$dictionaries/martakert_hyspell.fspl" "$dictionaries/wooorm_hyw.fspl" || status=1
"$out/swipe-sanitized" "$dictionaries/martakert_hyspell.fspl" "$dictionaries/wooorm_hyw.fspl" || status=1
"$out/swipe_stress" "$dictionaries/hayatar_hy.fspl" || status=1
"$out/swipe_stress-sanitized" "$dictionaries/hayatar_hy.fspl" || status=1
exit $status
