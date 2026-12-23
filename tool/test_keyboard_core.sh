#!/bin/bash
# Runs the keyboard core's tests on the macOS builder (the guest has no Swift).
set -euo pipefail
project_dir=$(cd "$(dirname "$0")/.." && pwd)
# The build folder stays off the shared project folder, where the compiler's file renames fail.
arguments=""
(( $# )) && arguments=$(printf "%q " "$@")
ssh builder "cd '$project_dir/HayatarKeyboardCore' && swift test --scratch-path \"\$HOME/Library/Caches/hayatar-keyboard-core-build\" $arguments" 2>&1
