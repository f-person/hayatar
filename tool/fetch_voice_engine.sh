#!/usr/bin/env bash
# Puts tinyasr's speech recognition engine (WebAssembly, Apache 2.0) where the keyboard's build takes it from, and
# with a folder as argument copies it there too: the build for one thread and the one for several. The engine is no
# part of this repository: it is downloaded once from the pinned commit of github.com/dkaraush/tinyasr and kept only
# while it matches the pinned checksums. Xcode runs this in the keyboard's build («Bundle the voice engine»).
# Usage: bash tool/fetch_voice_engine.sh [folder to copy the engine into]
set -euo pipefail

commit=c2e03f26442ab2e4b9e14c3919a85eede2f86d84
engine_directory="$(cd "$(dirname "$0")/.." && pwd)/HayatarKeyboard/Voice"

is_pinned() { [ -f "$1" ] && [ "$(shasum -a 256 "$1" | cut -d' ' -f1)" = "$2" ]; }

while read -r name checksum; do
  engine="$engine_directory/$name"
  if ! is_pinned "$engine" "$checksum"; then
    mkdir -p "$engine_directory"
    curl --fail --silent --show-error --location --output "$engine.download" \
      "https://raw.githubusercontent.com/dkaraush/tinyasr/$commit/web/$name"
    is_pinned "$engine.download" "$checksum" || { rm -f "$engine.download"; echo "error: the downloaded $name is not the pinned file" >&2; exit 1; }
    mv "$engine.download" "$engine"
  fi
  [ $# -eq 0 ] || { mkdir -p "$1"; cp "$engine" "$1/$name"; }
done <<'ENGINES'
tinyasr.wasm feaf674f85b66ff80243397f3c10f103d5eef92ffae277490601ea45af2eb0e7
tinyasr-mt.wasm 80207fee72bef4b7302531f47707c33529e33c2d49f2e6cb9b9f227e8c91676e
ENGINES
