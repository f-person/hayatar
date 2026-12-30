#!/usr/bin/env bash
# Puts tinyasr's speech recognition engine (WebAssembly, Apache 2.0) where the keyboard's build takes it from, and
# with a folder as argument copies it there too. The engine is no part of this repository: it is downloaded once
# from the pinned commit of github.com/dkaraush/tinyasr and kept only while it matches the pinned checksum.
# Xcode runs this in the keyboard's build («Bundle the voice engine»).
# Usage: bash tool/fetch_voice_engine.sh [folder to copy the engine into]
set -euo pipefail

commit=c2e03f26442ab2e4b9e14c3919a85eede2f86d84
checksum=feaf674f85b66ff80243397f3c10f103d5eef92ffae277490601ea45af2eb0e7
engine="$(cd "$(dirname "$0")/.." && pwd)/HayatarKeyboard/Voice/tinyasr.wasm"

is_pinned() { [ -f "$1" ] && [ "$(shasum -a 256 "$1" | cut -d' ' -f1)" = "$checksum" ]; }

if ! is_pinned "$engine"; then
  mkdir -p "$(dirname "$engine")"
  curl --fail --silent --show-error --location --output "$engine.download" \
    "https://raw.githubusercontent.com/dkaraush/tinyasr/$commit/web/tinyasr.wasm"
  is_pinned "$engine.download" || { rm -f "$engine.download"; echo "error: the downloaded voice engine is not the pinned file" >&2; exit 1; }
  mv "$engine.download" "$engine"
fi
[ $# -eq 0 ] || { mkdir -p "$1"; cp "$engine" "$1/tinyasr.wasm"; }
