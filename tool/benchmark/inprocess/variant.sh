#!/usr/bin/env bash
# Runs the in-process benchmark on a patched copy of the sources, to measure what one suspect costs.
#   bash variant.sh <baseline|noemoji|isolatedbar|both|noscan|noemoji-noscan>      (settings: same variables as run.sh)
# baseline     unpatched copy, for a like-for-like comparison
# noemoji      KeyboardKit no longer builds its invisible emoji keyboard behind the keys
# isolatedbar  only the suggestion bar observes suggestions, so the keys are not rebuilt when they change
# both         noemoji and isolatedbar together
# noscan       Hunspell skips its whole-dictionary similarity scan (MAXNGRAMSUGS 0 in the .aff files)
# noemoji-noscan   noemoji and noscan together
# The repository is not modified. Results: ../results/inprocess/<run name>-<variant>/
set -euo pipefail
variant="${1:?usage: variant.sh <baseline|noemoji|isolatedbar|both>}"
here="$(cd "$(dirname "$0")" && pwd)"
repository="$(cd "$here/../../.." && pwd)"
work="$HOME/Library/Caches/hayatar-benchmark-variants/$variant"
copy="$work/source"
export DERIVED="$work/derived"
mkdir -p "$copy/tool/benchmark" "$DERIVED"
for folder in Armenian SharedDefaults tool/benchmark/inprocess tool/benchmark/texts; do
  mkdir -p "$copy/$folder"
  rsync -a --delete "$repository/$folder/" "$copy/$folder/"
done
project="$copy/tool/benchmark/inprocess/InProcessBench.xcodeproj"
xcodebuild -resolvePackageDependencies -project "$project" -scheme Harness -derivedDataPath "$DERIVED/inprocess" > "$work/resolve.log" 2>&1

remove_emoji_keyboard() {
  local file="$DERIVED/inprocess/SourcePackages/checkouts/KeyboardKit/Sources/KeyboardKit/System/SystemKeyboard.swift"
  chmod u+w "$file"
  perl -0pi -e 's/        \.overlay\(emojiKeyboard, alignment: \.bottom\)\n//' "$file"
  ! grep -q 'overlay(emojiKeyboard' "$file" || { echo "emoji patch did not apply" >&2; exit 1; }
}
isolate_suggestion_bar() {
  local file="$copy/Armenian/KeyboardView.swift"
  perl -0pi -e '
    s/    \@EnvironmentObject private var autocompleteContext: AutocompleteContext\n/    private static let unobservedAutocompleteContext = AutocompleteContext()\n/;
    s/autocompleteContext: autocompleteContext,/autocompleteContext: Self.unobservedAutocompleteContext,/;
    s/    private var autocompleteToolbar: some View \{.*\z/    private var autocompleteToolbar: some View {\n        SuggestionBar(insertAutocompleteSuggestion: insertAutocompleteSuggestion)\n    }\n}\n\nprivate struct SuggestionBar: View {\n    let insertAutocompleteSuggestion: (AutocompleteSuggestion) -> Void\n\n    \@EnvironmentObject private var autocompleteContext: AutocompleteContext\n    \@EnvironmentObject private var keyboardContext: KeyboardContext\n\n    var body: some View {\n        ScrollView(.horizontal, showsIndicators: false) {\n            AutocompleteToolbar(\n                suggestions: autocompleteContext.suggestions,\n                locale: keyboardContext.locale,\n                suggestionAction: insertAutocompleteSuggestion\n            )\n        }\n        .opacity(keyboardContext.prefersAutocomplete ? 1 : 0)\n    }\n}\n/s;
  ' "$file"
  grep -q 'struct SuggestionBar' "$file" && grep -q 'Self.unobservedAutocompleteContext' "$file" || { echo "suggestion bar patch did not apply" >&2; exit 1; }
}
disable_dictionary_scan() {
  local file
  for file in "$copy"/Armenian/Dictionaries/*/*.aff; do printf '\nMAXNGRAMSUGS 0\n' >> "$file"; done
}
case "$variant" in
  baseline) ;;
  noemoji) remove_emoji_keyboard ;;
  isolatedbar) isolate_suggestion_bar ;;
  both) remove_emoji_keyboard; isolate_suggestion_bar ;;
  noscan) disable_dictionary_scan ;;
  noemoji-noscan) remove_emoji_keyboard; disable_dictionary_scan ;;
  *) echo "unknown variant $variant" >&2; exit 2 ;;
esac

rm -rf "$copy/tool/benchmark/results"
status=0
bash "$copy/tool/benchmark/inprocess/run.sh" || status=$?
mkdir -p "$here/../results/inprocess"
for run in "$copy/tool/benchmark/results/inprocess"/*/; do
  cp -R "${run%/}" "$here/../results/inprocess/$(basename "$run")-$variant"
done
exit "$status"
