#!/usr/bin/env bash
# Copies tinyasr's speech recognition engine (WebAssembly: the build for one thread and the one for several) from
# voice/engine into the folder given, after checking each file against its pinned checksum: a checkout without its
# Git LFS files holds short pointers in their place. Xcode runs this in the keyboard's build («Bundle the voice engine»).
# Usage: bash tool/bundle_voice_engine.sh <folder to copy the engine into>
set -euo pipefail

engine_directory="$(cd "$(dirname "$0")/.." && pwd)/voice/engine"
mkdir -p "$1"
while read -r name checksum; do
  [ "$(shasum -a 256 "$engine_directory/$name" | cut -d' ' -f1)" = "$checksum" ] \
    || { echo "error: voice/engine/$name is not the pinned file; run «git lfs pull»" >&2; exit 1; }
  cp "$engine_directory/$name" "$1/$name"
done <<'ENGINES'
tinyasr.wasm feaf674f85b66ff80243397f3c10f103d5eef92ffae277490601ea45af2eb0e7
tinyasr-mt.wasm 80207fee72bef4b7302531f47707c33529e33c2d49f2e6cb9b9f227e8c91676e
ENGINES
