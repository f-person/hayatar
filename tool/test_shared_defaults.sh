#!/bin/bash
# Runs the shared settings' tests on the macOS builder (the guest has no Swift). SharedDefaults is an Xcode
# framework, so the tests run in a package put together from SharedDefaults/*.swift and SharedDefaults/Tests/.
set -euo pipefail
project_dir=$(cd "$(dirname "$0")/.." && pwd)
arguments=""
(( $# )) && arguments=$(printf "%q " "$@")
ssh builder "bash -s -- '$project_dir' $arguments" 2>&1 <<'ON_BUILDER'
set -euo pipefail
project_dir=$1
shift
# One package per checkout, off the shared project folder (where the compiler's file renames fail); rsync replaces
# files by rename, so a run from the same checkout that is already building reads whole files.
package="$HOME/Library/Caches/hayatar-shared-defaults-tests-$(printf %s "$project_dir" | shasum | cut -c1-12)"
mkdir -p "$package/Sources/SharedDefaults" "$package/Tests/SharedDefaultsTests"
rsync -a --delete --include='*.swift' --exclude='*' "$project_dir/SharedDefaults/" "$package/Sources/SharedDefaults/"
rsync -a --delete "$project_dir/SharedDefaults/Tests/" "$package/Tests/SharedDefaultsTests/"
cat > "$package/Package.swift.$$" <<'MANIFEST'
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SharedDefaults",
    platforms: [.macOS(.v12)],
    targets: [
        .target(name: "SharedDefaults"),
        .testTarget(name: "SharedDefaultsTests", dependencies: ["SharedDefaults"]),
    ]
)
MANIFEST
if cmp -s "$package/Package.swift.$$" "$package/Package.swift"; then
    rm "$package/Package.swift.$$"
else
    mv "$package/Package.swift.$$" "$package/Package.swift"
fi
cd "$package"
swift test "$@"
ON_BUILDER
