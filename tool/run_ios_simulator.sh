#!/usr/bin/env bash
# Builds hayatar on the macOS builder and launches it on an iOS simulator.
# Usage: bash tool/run_ios_simulator.sh [simulator name]
set -euo pipefail

simulator_name="${1:-iPhone 18 Pro}"
project_directory="$(cd "$(dirname "$0")/.." && pwd)"

ssh -o BatchMode=yes builder "bash -s -- $(printf "%q %q" "$project_directory" "$simulator_name")" <<'REMOTE'
set -euo pipefail
cd "$1"
destination="platform=iOS Simulator,name=$2"
build_arguments=(-project hayatar.xcodeproj -scheme hayatar -configuration Debug -destination "$destination")

xcrun simctl bootstatus "$2" -b >/dev/null
# The index store cannot rename files on the shared project folder, so indexing stays off.
xcodebuild "${build_arguments[@]}" COMPILER_INDEX_STORE_ENABLE=NO build | grep -E "error:|BUILD (SUCCEEDED|FAILED)"
products_directory="$(xcodebuild "${build_arguments[@]}" -showBuildSettings 2>/dev/null | awk -F' = ' '/^ *BUILT_PRODUCTS_DIR /{print $2; exit}')"
xcrun simctl install "$2" "$products_directory/hayatar.app"
xcrun simctl launch "$2" dev.fperson.hayatar
REMOTE
