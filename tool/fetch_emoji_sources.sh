#!/usr/bin/env bash
# Downloads what tool/build_emoji_table.pl reads into misc/emoji/ (not tracked; Unicode License v3): Unicode's emoji
# list and CLDR's Armenian names and keywords. Needs unicode.org and raw.githubusercontent.com, which a guest's
# proxy refuses unless they are allowed; on the host it runs as it is.
# Usage: bash tool/fetch_emoji_sources.sh
# A newer Unicode or CLDR release is a change of the two versions below, then a run of the build script.
set -euo pipefail
emoji_version=17.0.0
cldr_release=release-48

sources="$(cd "$(dirname "$0")/.." && pwd)/misc/emoji"
cldr="https://raw.githubusercontent.com/unicode-org/cldr/$cldr_release/common"
mkdir -p "$sources"
curl -fL --output-dir "$sources" \
  -o emoji-test.txt "https://unicode.org/Public/$emoji_version/emoji/emoji-test.txt" \
  -o annotations-hy.xml "$cldr/annotations/hy.xml" \
  -o annotations-derived-hy.xml "$cldr/annotationsDerived/hy.xml"
ls -l "$sources"
