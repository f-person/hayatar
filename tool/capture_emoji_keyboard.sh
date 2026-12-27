#!/usr/bin/env bash
# Records the iOS emoji keyboard as it opens from the iOS Armenian keyboard in a plain text field, on an iOS simulator of
# the macOS builder: screenshots and screen trees of the panel and its categories, what a tap and a held delete write,
# the skin-tone menu, the search with the results of every query in tool/emoji_keyboard/queries.tsv and what tapping
# them writes, and a film of the changes between letters, panel and search; then measures them.
# Usage: bash tool/capture_emoji_keyboard.sh [simulator name]         default: iPhone 18 Pro Emoji
#
# Settings (environment variables, all optional):
#   APPEARANCE   light | dark system appearance                       default: light
#   PHASES       phases to run, in order          default: "panel insert tones search searchtaps film" in light,
#                (and searchlook: the search's look only)            "panel tones searchlook film" in dark
#   QUERIES      the table of searches, from the project folder      default: tool/emoji_keyboard/queries.tsv
#   SKIP_BUILD   1 = use the hayatar build already installed
#   APP_FROM     a simulator to copy the installed hayatar app from, or a hayatar.app on the builder, in place of
#                building it
#   ERASE        1 = erase the simulator first, so iOS has no memory of emoji used (needs a build or APP_FROM)
#
# The simulator is created (iPhone 18 Pro, newest iOS) when missing and given the Armenian and emoji keyboards only:
# with the emoji keyboard enabled, every keyboard shows an emoji key in place of the globe, which would change the other
# captures, so it stays off the simulators they use. iOS reads the keyboard list at boot, so the simulator is rebooted
# when the list had to change. A run starting with `panel` first resets the emoji preferences, which brings back the
# default frequently used emoji, but iOS keeps a second record of use that refills them after the first tap; ERASE=1
# starts from a clean simulator.
# Results: misc/emoji-reference/<device>-ios<version>-<appearance>/<phase>/ (screenshots, trees, steps.tsv, films) and
#          reference/keyboard/<device>-ios<version>/armenian/emoji/*.tsv (tracked; written by
#          tool/emoji_keyboard/tables.py, measure.py and compare_cldr.py, which needs misc/emoji from
#          tool/fetch_emoji_sources.sh), misc/emoji-reference/search-rule-check.tsv (explain_search.py)
set -euo pipefail

simulator_name="${1:-iPhone 18 Pro Emoji}"
appearance="${APPEARANCE:-light}"
case "$appearance" in light) default_phases="panel insert tones search searchtaps film" ;; dark) default_phases="panel tones searchlook film" ;;
  *) echo "unknown APPEARANCE: $appearance" >&2; exit 1 ;; esac
phases="${PHASES:-$default_phases}"
project_directory="$(cd "$(dirname "$0")/.." && pwd)"
simulator_tools=/mnt/claude-config/skills/ios-simulator/scripts
source "$project_directory/tool/lib/simulator.sh"

ssh -o BatchMode=yes builder "bash -s -- $(printf '%q %q %q' "$simulator_name" "${ERASE:-0}" "${APP_FROM:-}")" <<'REMOTE'
set -euo pipefail
simulator_name="$1" erase="$2" app_from="$3"
if ! xcrun simctl list devices available | grep -qF "    $simulator_name ("; then
  runtime="$(xcrun simctl list runtimes available | awk '/^iOS / { last = $NF } END { print last }')"
  xcrun simctl create "$simulator_name" com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro "$runtime" >/dev/null
fi
# The app is copied before an erase, so it can come from the simulator being erased.
if [ -n "$app_from" ]; then
  staging="$(mktemp -d)"
  if [ -d "$app_from" ]; then app="$app_from"; else app="$(xcrun simctl get_app_container "$app_from" dev.fperson.hayatar app)"; fi
  cp -R "$app" "$staging/hayatar.app"
fi
if [ "$erase" = 1 ]; then
  xcrun simctl shutdown "$simulator_name" 2>/dev/null || true
  xcrun simctl erase "$simulator_name"
fi
xcrun simctl boot "$simulator_name" 2>/dev/null || true
xcrun simctl bootstatus "$simulator_name" -b >/dev/null
if [ -n "$app_from" ]; then
  xcrun simctl install "$simulator_name" "$staging/hayatar.app"
  rm -rf "$staging"
fi
REMOTE

[ "${SKIP_BUILD:-0}" = 1 ] || [ -n "${APP_FROM:-}" ] || run_app_in_simulator "$project_directory" "$simulator_name"
staged_simulator_tools="$(stage_simulator_tools)"

run_name="$(ssh -o BatchMode=yes builder "bash -s -- $(printf '%q %q %q %q %q %q' "$simulator_name" "$appearance" "$phases" "$project_directory" "$staged_simulator_tools" "${QUERIES:-tool/emoji_keyboard/queries.tsv}")" <<'REMOTE'
set -euo pipefail
simulator_name="$1" appearance="$2" phases="$3" project_directory="$4" simulator_tools="$5" queries_file="$6"
source "$project_directory/tool/lib/simulator.sh"
tools="$project_directory/tool/emoji_keyboard"
queries="$project_directory/${queries_file}"
console="$(mktemp)"
recorder=""
trap '[ -z "$recorder" ] || kill -INT "$recorder" 2>/dev/null; stop_app; rm -rf "$console" "$simulator_tools"' EXIT

keyboards="$(xcrun simctl spawn "$simulator_name" defaults read .GlobalPreferences AppleKeyboards 2>/dev/null | tr -d ' \n' || true)"
if [ "$keyboards" != '("hy@sw=Armenian;hw=Automatic","emoji@sw=Emoji")' ]; then
  xcrun simctl spawn "$simulator_name" defaults write .GlobalPreferences AppleKeyboards -array "hy@sw=Armenian;hw=Automatic" "emoji@sw=Emoji"
  xcrun simctl spawn "$simulator_name" defaults write .GlobalPreferences AppleKeyboardsExpanded -bool true
  xcrun simctl shutdown "$simulator_name"
  xcrun simctl boot "$simulator_name"
  xcrun simctl bootstatus "$simulator_name" -b >/dev/null
fi
xcrun simctl spawn "$simulator_name" defaults write com.apple.keyboard.preferences KeyboardLastUsedForLanguage -dict-add hy "hy@sw=Armenian;hw=Automatic"
xcrun simctl ui "$simulator_name" appearance "$appearance"

device_type="$(xcrun simctl list devices available -j | perl -MJSON::PP -0e '
  my ($name) = @ARGV; my $all = decode_json(<STDIN>)->{devices};
  for (map { @$_ } values %$all) { if ($_->{name} eq $name) { print $_->{deviceTypeIdentifier}; last } }' "$simulator_name")"
ios_version="$(xcrun simctl getenv "$simulator_name" SIMULATOR_RUNTIME_VERSION)"
run_name="$(printf '%s-ios%s' "${device_type##*.}" "$ios_version" | tr 'A-Z' 'a-z')"
results_directory="$project_directory/misc/emoji-reference/$run_name-$appearance"
mkdir -p "$results_directory"

# Opens the app's field of an input state (default: a plain empty text field) with the Armenian keyboard; further
# arguments go to the app. Its console is kept with the time each line arrived.
launch_field() {
  local state_id="${1:-keyboardType.default}"
  [ "$#" -eq 0 ] || shift
  stop_app
  : > "$console"
  xcrun simctl launch --console "$simulator_name" "$bundle_identifier" \
    -inputStateCaptureKeyboard armenian -inputStateCaptureOnly "$state_id" "$@" 2>&1 < /dev/null |
    perl -MTime::HiRes -ne '$| = 1; printf "%.3f\t%s", Time::HiRes::time(), $_' > "$console" &
  local waited=0
  until grep -q $'\tCAPTURE\tready\t' "$console"; do
    sleep 1
    waited=$((waited + 1))
    grep -q $'\tCAPTURE\terror\t' "$console" && { grep $'\tCAPTURE\terror' "$console" >&2; exit 1; }
    [ "$waited" -lt 40 ] || { echo "the text field never became ready" >&2; exit 1; }
  done
}

# Runs interaction steps into a phase's folder and keeps the field's text after each in steps.tsv.
drive() {
  local folder="$results_directory/$1"
  shift
  mkdir -p "$folder"
  perl "$tools/interact.pl" "$simulator_name" "$folder" "$@" < /dev/null >> "$folder/steps.tsv"
}

start_phase() {
  local phase="$1"
  shift
  rm -rf "$results_directory/$phase"
  mkdir -p "$results_directory/$phase"
  echo "$phase" >&2
  launch_field "$@"
}

keep_console() { grep $'\tCAPTURE\t' "$console" >> "$results_directory/$1/console.tsv" || true; }

categories=("Smileys & People" "Animals & Nature" "Food & Drink" "Activity" "Travel & Places" "Objects" "Symbols" "Flags" "Frequently Used")

for phase in $phases; do
  case "$phase" in
    panel)
      xcrun simctl spawn "$simulator_name" defaults delete com.apple.EmojiPreferences 2>/dev/null || true
      start_phase panel
      steps=(letters="w 0.5" emoji "rest=w 1")
      for index in "${!categories[@]}"; do steps+=("tap:${categories[$index]} category" "category-$((index + 1))=w 1"); done
      steps+=("tap:Smileys & People category" "w 1" "dragged=t 300 650 f 150 650 1" "dragged-settled=w 1"
        "dragged-short=t 300 650 f 230 650 1" "dragged-short-settled=w 1"
        "abc=t 42.5 839.8" "abc-settled=w 1" "back=t 42.5 839.8" "back-settled=w 1")
      drive panel "${steps[@]}"
      ;;
    insert)
      # The app reports every change of the field («Nice 👍🏽») on its console, each with the time it arrived, and puts
      # the field back, so a tap shows what it wrote and a held delete shows each letter it took and when.
      start_phase insert documentContext.afterEmoji -inputStateCaptureTypingReport 1
      drive insert emoji "tap:Smileys & People category" "smileys=w 1" "tap-1=tap:😀" "tap-2=tap:😃" "tap-3=tap:😄" \
        "panel-after-taps=w 0.5" "delete-tap=tap:delete" "w 1" "hold-delete-1=hold:delete:1" "w 1" "hold-delete-3=hold:delete:3" "w 1" \
        "tap:Frequently Used category" "frequently-used=w 1"
      keep_console insert
      ;;
    tones)
      # The panel keeps its place between launches; the thumb is among the frequently used.
      start_phase tones
      thumbs="👍|👍🏻|👍🏼|👍🏽|👍🏾|👍🏿"
      if [ "$appearance" = light ]; then
        drive tones emoji "tap:Frequently Used category" "rest=w 1" "held=burst:$thumbs:1.5" "menu=w 1" "tone-3=tone:3" "after-tone=w 1" \
          "held-again=burst:👍🏽:1.5" "menu-again=w 1" "outside=t 316 739" "after-outside=w 1" "plain-held=burst:😀:1.5" "after-plain=w 1"
        launch_field
        drive tones relaunched-letters="w 0.5" emoji "relaunched=w 1"
      else
        # The look only; choosing the plain thumb at the end makes iOS forget the tone the light run chose.
        drive tones emoji "tap:Frequently Used category" "rest=w 1" "held=burst:$thumbs:1.5" "menu=w 1" "tone-0=tone:0" "after-tone=w 1"
      fi
      ;;
    search)
      start_phase search
      steps=(emoji "field=t 201 516" "field-settled=w 1" "empty=results")
      while IFS=$'\t' read -r id query _; do
        case "$id" in ''|'#'*) continue ;; esac
        steps+=(clear "q-$id=type:$query" "r-$id=results")
      done < "$queries"
      steps+=(clear "empty-delete=tap:delete" "kat=type:կատ" "letter-delete=tap:delete"
        "face=t 42.5 839.8" "face-settled=w 1" "reopen=t 201 516" "reopen-settled=w 1"
        "done=tap:արված է" "done-settled=w 1" "emoji-again=t 42.5 839.8" "emoji-again-settled=w 1"
        "field-again=t 201 516" clear "but=type:բութ" "but-held=burst:@29.5,564.5:1.5" "but-after=w 1")
      drive search "${steps[@]}"
      ;;
    searchtaps)
      # A field reports only the start of a long text, so each query taps its results into a fresh, empty field.
      rm -rf "$results_directory/searchtaps"
      echo searchtaps >&2
      while IFS=$'\t' read -r id query taps _; do
        case "$id" in ''|'#'*) continue ;; esac
        [ "$taps" -gt 0 ] || continue
        launch_field
        steps=(emoji "t 201 516" "w 1" clear "again-$id=type:$query")
        for tap in $(seq "$taps"); do steps+=("tap-$id-$tap=t $((8 + 53 * (tap - 1) + 21)).5 564.5"); done
        drive searchtaps "${steps[@]}" "used-$id=w 0.5"
      done < "$queries"
      launch_field
      drive searchtaps emoji "t 201 516" "w 1" clear "empty-after=results"
      ;;
    searchlook)
      start_phase searchlook
      drive searchlook emoji "rest=w 1" "field=t 201 516" "field-settled=w 1" "q-kat=type:կատ" "nomatch=type:քքք" "face=t 42.5 839.8" "face-settled=w 1"
      ;;
    film)
      # One film of letters → panel → a category → an emoji held, then tapped twice → search → a letter typed → panel
      # → letters, with a pause after each change. The panel keeps its place between launches, so it is first sent back
      # to the frequently used emoji.
      start_phase film
      drive film emoji "w 1" "tap:Frequently Used category" "w 1" "t 42.5 839.8" "w 1"
      mv "$results_directory/film/steps.tsv" "$results_directory/film/preparation.tsv"
      # simctl cannot write into a folder shared with the guest, so the film is made beside it and copied in.
      film_staging="$(mktemp -d)"
      for attempt in 1 2 3; do
        # A background job of a script ignores SIGINT, which is what ends a recording; perl gives the recorder it back.
        perl -e '$SIG{INT} = "DEFAULT"; exec @ARGV' xcrun simctl io "$simulator_name" recordVideo --codec h264 --force "$film_staging/film.mov" \
          > "$film_staging/recorder.log" 2>&1 &
        recorder=$!
        for _ in $(seq 60); do grep -q 'Recording started' "$film_staging/recorder.log" && break; sleep 0.5; done
        grep -q 'Recording started' "$film_staging/recorder.log" && break
        echo "the recorder did not start (attempt $attempt): $(tail -1 "$film_staging/recorder.log")" >&2
        kill -TERM "$recorder" 2>/dev/null || true
        wait "$recorder" 2>/dev/null || true
        recorder=""
        # A recorder that was killed leaves the simulator believing a recording is still running, until it restarts.
        if grep -q 'already in progress' "$film_staging/recorder.log"; then
          xcrun simctl shutdown "$simulator_name"
          xcrun simctl boot "$simulator_name"
          xcrun simctl bootstatus "$simulator_name" -b >/dev/null
          launch_field
        fi
      done
      [ -n "$recorder" ] || { echo "no film: the recorder never started" >&2; exit 1; }
      perl -MTime::HiRes -e 'printf "%.3f\n", Time::HiRes::time()' > "$results_directory/film/recording-started.txt"
      sleep 1
      # Unnamed steps take no screenshot, which would hold up the film; tables.py finds each change by its step.
      drive film "w 1" "t 42.5 839.8" "w 1.5" "tap:Animals & Nature category" "w 1.5" "t 30 585 1" "w 1.5" "t 30 623.7" "w 1.5" \
        "t 30 623.7" "w 1.5" "t 201 516" "w 1.5" "type:կ" "w 1.5" "t 42.5 839.8" "w 1.5" "t 42.5 839.8" "w 1.5"
      kill -INT "$recorder"
      wait "$recorder" || true
      recorder=""
      for _ in $(seq 20); do grep -q 'Wrote video' "$film_staging/recorder.log" && break; sleep 0.5; done
      cp "$film_staging/film.mov" "$results_directory/film/film.mov"
      # The build stays off the shared project folder, where the compiler's file renames fail.
      swiftc -O "$tools/film_frames.swift" -o "$film_staging/film_frames" 2>"$film_staging/compile.log" || { cat "$film_staging/compile.log" >&2; exit 1; }
      mkdir -p "$film_staging/frames"
      FRAMES="$film_staging/frames" "$film_staging/film_frames" "$film_staging/film.mov" 402 > "$results_directory/film/frames.tsv"
      mkdir -p "$results_directory/film/frames"
      cp "$film_staging/frames/"*.jpg "$results_directory/film/frames/"
      rm -rf "$film_staging"
      ;;
    *) echo "unknown phase: $phase" >&2; exit 1 ;;
  esac
done
xcrun simctl ui "$simulator_name" appearance light
echo "$run_name"
REMOTE
)"
results_directory="$project_directory/misc/emoji-reference/$run_name-$appearance"
reference_directory="$project_directory/reference/keyboard/$run_name/armenian/emoji"
mkdir -p "$reference_directory"
python3 "$project_directory/tool/emoji_keyboard/tables.py" "$results_directory" "$reference_directory" "$appearance"
bash "$project_directory/tool/emoji_keyboard/measure.sh" "$results_directory" "$reference_directory" "$appearance"
if [[ " $phases " == *" search "* ]]; then
  # The rule behind the results, checked on the search index iOS ships (Apple's data: the check stays under misc/).
  ssh -o BatchMode=yes builder "bash -s -- $(printf '%q %q %q' "$simulator_name" "$project_directory" "$reference_directory/search-results.tsv")" \
    > "$project_directory/misc/emoji-reference/search-rule-check.tsv" <<'REMOTE'
set -euo pipefail
simulator_name="$1" project_directory="$2" results="$3"
index="$(xcrun simctl getenv "$simulator_name" IPHONE_SIMULATOR_ROOT)/System/Library/PrivateFrameworks/CoreEmoji.framework/hy.lproj"
staging="$(mktemp -d)"
trap 'rm -rf "$staging"' EXIT
plutil -convert json -o "$staging/terms.json" "$index/term_index.plist"
plutil -convert json -o "$staging/documents.json" "$index/document_index.plist"
python3 "$project_directory/tool/emoji_keyboard/explain_search.py" "$staging/terms.json" "$staging/documents.json" "$results"
REMOTE
  emoji_sources="$project_directory/misc/emoji"
  [ ! -f "$emoji_sources/annotations-hy.xml" ] || python3 "$project_directory/tool/emoji_keyboard/compare_cldr.py" \
    "$emoji_sources/annotations-hy.xml" "$emoji_sources/annotations-derived-hy.xml" "$reference_directory/search-results.tsv" \
    > "$reference_directory/search-vs-cldr.tsv"
fi
echo "$reference_directory"
