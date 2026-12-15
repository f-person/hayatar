#!/usr/bin/env bash
# Builds the compiler tool and the test programs (macOS, Xcode command line tools). Prints the output folder.
# Each test is built three times: against upstream Hunspell (point HUNSPELL_SOURCE at its src/hunspell
# folder), against the Hunspell copy the app ships (suffix -shipped), and against upstream with the
# address and undefined-behaviour sanitizers on fastspell's own code (suffix -sanitized).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
out="${FASTSPELL_BUILD:-$HOME/Library/Caches/fastspell}"
upstream="${HUNSPELL_SOURCE:-$here/../../hunspell/src/hunspell}"
shipped="$here/../Armenian/Hunspell"
mkdir -p "$out/objects"
flags=(-std=c++17 -O2 -Wall -Wextra -I "$here/include")
sanitizer=(-fsanitize=address,undefined -fno-sanitize-recover=undefined -g)

library_objects=()
sanitized_objects=()
for source in "$here"/src/*.cpp; do
  name="$(basename "$source" .cpp)"
  clang++ "${flags[@]}" -c "$source" -o "$out/objects/$name.o"
  clang++ "${flags[@]}" "${sanitizer[@]}" -c "$source" -o "$out/objects/$name.sanitized.o"
  library_objects+=("$out/objects/$name.o")
  sanitized_objects+=("$out/objects/$name.sanitized.o")
done
clang++ "${flags[@]}" "${library_objects[@]}" "$here/tools/compile.cpp" -o "$out/fastspell-compile"
clang++ "${flags[@]}" "${sanitizer[@]}" "${sanitized_objects[@]}" "$here/tools/compile.cpp" -o "$out/fastspell-compile-sanitized"

upstream_objects=()
for source in affentry affixmgr csutil filemgr hashmgr hunspell hunspelltrace hunzip phonet replist suggestmgr; do
  [ "$out/objects/upstream-$source.o" -nt "$upstream/$source.cxx" ] || clang++ -std=c++17 -O2 -w -DHUNSPELL_STATIC -I "$upstream" -c "$upstream/$source.cxx" -o "$out/objects/upstream-$source.o"
  upstream_objects+=("$out/objects/upstream-$source.o")
done
shipped_objects=()
for source in affentry affixmgr csutil dictmgr filemgr hashmgr hunspell hunzip phonet replist suggestmgr; do
  [ "$out/objects/shipped-$source.o" -nt "$shipped/$source.mm" ] || clang++ -x objective-c++ -std=gnu++20 -O2 -w -I "$shipped" -c "$shipped/$source.mm" -o "$out/objects/shipped-$source.o"
  shipped_objects+=("$out/objects/shipped-$source.o")
done

for test in "$here"/tests/*.cpp; do
  name="$(basename "$test" .cpp)"
  clang++ "${flags[@]}" -w -DHUNSPELL_STATIC -I "$upstream" -c "$test" -o "$out/objects/test.o"
  clang++ "${library_objects[@]}" "${upstream_objects[@]}" "$out/objects/test.o" -o "$out/$name"
  clang++ "${flags[@]}" "${sanitizer[@]}" -w -DHUNSPELL_STATIC -I "$upstream" -c "$test" -o "$out/objects/test.o"
  clang++ "${sanitizer[@]}" "${sanitized_objects[@]}" "${upstream_objects[@]}" "$out/objects/test.o" -o "$out/$name-sanitized"
  clang++ -x objective-c++ "${flags[@]}" -w -DREFERENCE_IS_SHIPPED_COPY -I "$shipped" -c "$test" -o "$out/objects/test.o"
  clang++ "${library_objects[@]}" "${shipped_objects[@]}" "$out/objects/test.o" -o "$out/$name-shipped"
done
echo "$out"
