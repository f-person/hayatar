#!/usr/bin/env bash
# Screenshots Hayatar's emoji key, panel and search on an iOS simulator of the macOS builder. Every picture starts
# from a fresh field and plays its steps through the key driver, which taps what the keyboard reports having drawn.
# Usage: bash tool/capture_hayatar_emoji.sh [simulator name]
#
# Settings (environment variables, all optional):
#   APPEARANCE   light | dark system appearance            default: light
#   THEME        standard | brown | darkRed | teal | pink | carrot | red | orange | yellow | green | blue | violet keyboard theme   default: standard
#   SKIP_BUILD   1 = use the hayatar build already installed
#
# Results: misc/hayatar-emoji/<simulator>[-<theme>]-<appearance>/<picture>.png and texts.tsv (the field's text after
# each picture's steps)
set -euo pipefail

simulator_name="${1:-iPhone 18 Pro}"
appearance="${APPEARANCE:-light}"
theme="${THEME:-standard}"
project_directory="$(cd "$(dirname "$0")/.." && pwd)"
run_name="$(printf '%s' "$simulator_name" | tr 'A-Z ' 'a-z-' | tr -d '()')"
[ "$theme" = standard ] || run_name="$run_name-$theme"
results_directory="$project_directory/misc/hayatar-emoji/$run_name-$appearance"
simulator_tools=/mnt/claude-config/skills/ios-simulator/scripts
source "$project_directory/tool/lib/simulator.sh"

[ "${SKIP_BUILD:-0}" = 1 ] || run_app_in_simulator "$project_directory" "$simulator_name"
staged_simulator_tools="$(stage_simulator_tools)"

ssh -o BatchMode=yes builder "bash -s -- $(printf "%q %q %q %q %q %q" "$simulator_name" "$results_directory" "$project_directory" \
  "$staged_simulator_tools" "$theme" "$appearance")" <<'REMOTE'
set -euo pipefail
simulator_name="$1" results_directory="$2" project_directory="$3" simulator_tools="$4" theme="$5" appearance="$6"
source "$project_directory/tool/lib/simulator.sh"
state_id=keyboardType.default
console="$(mktemp)"
work_directory="$(mktemp -d)"
trap 'stop_app; rm -rf "$console" "$work_directory" "$simulator_tools"' EXIT

xcrun simctl bootstatus "$simulator_name" -b >/dev/null
# The driver takes a name that begins another simulator's name for both, so it gets the identifier.
device="$(xcrun simctl list devices available | awk -v name="$simulator_name" 'index($0, "    " name " (") == 1 && match($0, /[0-9A-F-]{36}/) { print substr($0, RSTART, RLENGTH); exit }')"
xcrun simctl ui "$simulator_name" appearance "$appearance"
rm -rf "$results_directory"
mkdir -p "$results_directory"
select_keyboard hayatar
drawn_keys_file="$(xcrun simctl get_app_container "$simulator_name" "$bundle_identifier" groups | cut -f2 | head -1)/drawn-keys.tsv"
printf 'picture\tsteps\tfield text\n' > "$results_directory/texts.tsv"

# picture <name> <step>...
picture() {
  local name="$1"
  shift
  stop_app
  : > "$console"
  rm -f "$drawn_keys_file"
  xcrun simctl launch --console "$simulator_name" "$bundle_identifier" \
    -inputStateCaptureKeyboard "$keyboard_language" -inputStateCaptureOnly "$state_id" \
    -inputStateCaptureTheme "$theme" -inputStateCaptureEmojiKey on > "$console" 2>&1 < /dev/null &
  local waited=0
  until grep -q $'^CAPTURE\tready\t'"$state_id"$'\t' "$console"; do
    sleep 1
    waited=$((waited + 1))
    [ "$waited" -lt 40 ] || { echo "$name: $state_id never became ready" >&2; exit 1; }
  done
  local text
  text="$(perl "$simulator_tools/keyboard_driver.pl" --drawn-keys "$drawn_keys_file" "${device:-$simulator_name}" "$work_directory" "$@" wait:1 \
    < /dev/null | tail -1 | cut -f4)"
  simulator_screenshot "$simulator_name" "$results_directory/$name.png"
  printf '%s\t%s\t%s\n' "$name" "$*" "$text" >> "$results_directory/texts.tsv"
  echo "$name: $text"
}

picture keys observe
picture panel tap:emoji
picture panel-animals tap:emoji tap:emoji-category3
picture panel-flags tap:emoji tap:emoji-category9
# Left where the animals end, so that two sections and their titles show.
picture panel-two-sections tap:emoji tap:emoji-category4 tap:emoji-category3
# Every section at its start, for its title.
for section in 2 4 5 6 7 8; do picture "panel-section-$section" tap:emoji "tap:emoji-category$section"; done
picture panel-chosen tap:emoji tap:emoji-cell1 tap:emoji-cell2 tap:emoji-letters
picture panel-recent tap:emoji tap:emoji-cell3 tap:emoji-letters tap:emoji
picture search-empty tap:emoji tap:emoji-search
picture search-query tap:emoji tap:emoji-search type:սիր
picture search-chosen tap:emoji tap:emoji-search type:սիր tap:emoji-result1 tap:emoji-result2
picture search-nothing tap:emoji tap:emoji-search type:ֆֆֆ
picture search-ended tap:emoji tap:emoji-search type:դրոշ tap:emoji-result1 tap:return type:ա
picture search-kept tap:emoji tap:emoji-search type:կատ tap:emoji
# A waving hand, found by search, is then the first of the emoji used lately; held, it offers its skin tones and,
# below it, to clear the emoji used lately.
picture tones tap:emoji tap:emoji-search type:թափ tap:emoji-result1 tap:emoji tap:emoji-category1 hold:emoji-cell1:1
# Held, a place among the emoji used lately offers to clear them. The cleared panel opens on the smileys; one emoji
# chosen there is then alone under a title cut short.
picture recent-cleared tap:emoji tap:emoji-category1 hold:emoji-cell1:1 tap:emoji-clear-recent
picture recent-one tap:emoji tap:emoji-cell1 tap:emoji-letters tap:emoji tap:emoji-category1
picture recent-menu tap:emoji tap:emoji-category1 hold:emoji-cell1:1
REMOTE
echo "$results_directory"
