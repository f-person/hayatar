# Hayatar

This project is an attempt in building an Armenian keyboard for iOS and iPadOS that
feels native and is usable :).

Join the discussion on [Telegram](https://t.me/hayatar_keyboard).

## Roadmap

The short-term and mid-term roadmap is in [issues](https://github.com/f-person/hayatar/issues).
Longer-term stuff is below:

1. Add instructions for installing the keyboard to the main app
1. Add alternative Armenian layouts (e.g. typewriter)

## Acknowledgements

* [KeyboardKit](https://github.com/KeyboardKit/KeyboardKit), the package the keyboard was built on
  until its own code replaced it
* [ArmenianKeyboard](https://github.com/deimusmeister/ArmenianKeyboard) for existing :)
* [Hunspell](https://hunspell.github.io), whose dictionary format the word suggestions read and whose
  iOS port ([Hunspell-iOS](https://github.com/aaronSig/Hunspell-iOS)) powered them before fastspell
* [Armenian spell checker dictionary](https://addons.mozilla.org/en-US/firefox/addon/armenian-spell-checker-diction/),
  the dictionary that powers the spell checking
* My friends and everyone from the [discussion chat](https://t.me/hayatar_keyboard)
  for using the keyboard and giving feedback
* My friends who are not using iOS but support the project and provide input

## Support
If you enjoy the app and want to support what I do


<a href="https://www.buymeacoffee.com/fperson" target="_blank"><img src="https://cdn.buymeacoffee.com/buttons/default-orange.png" alt="Buy Me A Coffee" height="41"  width="174"></a>

## Development

### Input states testing ground

The app's **Input States** tab lists every situation a keyboard can be shown in (keyboard type,
return key, autocapitalization, content type, text around the caret, ...) as a live field with a
note on when it occurs. The catalog is `hayatar/src/InputStates/InputStateCatalog.swift`; add a
state there and it appears in the tab and in the captures.

`bash tool/capture_input_states.sh` screenshots every state with the iOS English keyboard, the iOS
Armenian keyboard and Hayatar on a simulator and writes a side-by-side comparison page to
`misc/input-states/<simulator>-<appearance>/index.html`. Settings are listed at the top of the script.
`ONLY=<id prefix>` recaptures a few states into the existing run. The page marks, and can filter, the
states where iOS shows its own keyboard in place of Hayatar (number and phone pads, ASCII-only and
secure fields); it finds them by comparing pictures.
A field can only ask iOS for a language, and iOS then opens the keyboard it last used for that
language, so the script sets that preference in the simulator before each pass (Hayatar and the iOS
Armenian keyboard share the language `hy`). When the Hayatar extension crashes, iOS shows its own
Armenian keyboard in its place: a Hayatar capture that looks like the iOS one means a crash, with a
report in `~/Library/Logs/DiagnosticReports` on the Mac.

### Recorded iOS behaviour

`bash tool/record_keyboard_scenarios.sh` plays the typing scenarios of `tool/keyboard_scenarios.tsv`
on the iOS Armenian keyboard by script and records what iOS did after every step: the field's text,
the page shown, and every key's rectangle. The recordings in `reference/keyboard/` are what a
rewritten keyboard is tested against. The script reads keys from the screen's accessibility tree,
which lists the keys of iOS's own keyboards and none of a keyboard extension's; long multi-line
text comes back shortened there.

`KEYBOARD=hayatar bash tool/record_keyboard_scenarios.sh` replays the same scenarios on Hayatar and
prints every step that differs from the iOS recording. To make its keys tappable, the keyboard keeps
a file of the keys it drew (`HayatarKeyboard/DrawnKeysReport.swift`, compiled for the simulator only) in the
app group container, and the script reads it from the simulator's disk.

### Measured iOS keyboards

`bash tool/measure_keyboard_metrics.sh` measures every key of the iOS English and iOS Armenian
keyboards in a capture: touch area, drawn box, corner radius, face and background colour, shadow,
glyph box and colour. The tables go to `reference/keyboard/<simulator>-ios<version>/<keyboard>/metrics-<appearance>/`
and a comparison page to `misc/keyboard-metrics/`. Touch areas come from the accessibility tree
(recorded by the capture run); everything drawn is measured from the screenshot's pixels.

The simulator scripts these tools share (build and run, the key driver, keyboard choice, screenshots)
live in tup's `ios-simulator` skill; `tool/lib/simulator.sh` is the only place that names it.

The capture script also takes `APPEARANCE=dark`, `ORIENTATION=landscape`, `BACKDROP=<RRGGBB>` (a colour
behind the keyboard, to see how much of it shows through) and another simulator's name; each gets its
own folder and, after `tool/measure_keyboard_metrics.sh <folder name>`, its own tables under
`reference/keyboard/`, including what is drawn in the band above the keys (`suggestion-bar-<appearance>/`).

`bash tool/capture_key_presses.sh` holds keys down by script while taking a burst of screenshots, on
all three keyboards, and measures what each hold changes on screen (`misc/key-presses/`).

`bash tool/measure_caret_mode.sh` measures space-bar caret mode (hold the space bar, slide to move the caret) on the
iOS Armenian and iOS English keyboards: each row of `tool/caret_mode/experiments.tsv` is a scripted hold, swipe or drag,
filmed and measured frame by frame (how long until the keys blank, the fade, the colours, where the caret goes, when
the keys return) with the field's text afterwards. Tables go to
`reference/keyboard/<simulator>-ios<version>/<keyboard>/caret-mode-<appearance>/`. `KEYBOARDS=hayatar` measures the
new keyboard the same way into `misc/caret-mode/` and prints where its summary differs from the iOS one;
`ONLY=<name prefix>` runs a few experiments, `APPEARANCE=dark` the dark colours. The script holds the settings.

`docs/rewrite-requirements.md` holds the decisions and measured facts the rewritten keyboard follows.

### Keyboard core

`HayatarKeyboardCore/` is the rewritten keyboard's logic as a plain Swift package with no UIKit: where every key sits
(`KeyboardLayout`), what a key press does to the text (`TypingSession`) and when capitals are due. Its tests replay
`tool/keyboard_scenarios.tsv` against the results recorded on iOS and compare key boxes with `reference/keyboard`.

```sh
bash tool/test_keyboard_core.sh                       # every test, on the builder
bash tool/test_keyboard_core.sh --filter TypingScenarioTests
```

`reference/keyboard/input-states.tsv` is a copy of a capture run's `states.tsv` (each state's field settings and
starting text); copy it again after adding a state to `InputStateCatalog`.

### The keyboard extension

`HayatarKeyboard/` is the keyboard extension ("Armenian" in the keyboard list, bundle identifier
`dev.fperson.hayatar.Armenian`): it draws what the core computes with plain layers and feeds it touches. It
replaced the extension built on KeyboardKit and Hunspell on 2026-12-24 and kept that extension's identifier, so
a keyboard already switched on stays switched on. The tools know it as `hayatar`:

```sh
bash tool/capture_input_states.sh                                        # screenshots of every input state
KEYBOARD=hayatar bash tool/record_keyboard_scenarios.sh                  # typing scenarios against iOS
KEYBOARDS="armenian hayatar" bash tool/capture_key_presses.sh            # held keys: popup, alternatives
```

The Hunspell-format sources of the dictionaries are in `dictionaries/`.

Suggestions come from `fastspell` (a local Swift package over its C interface) reading compiled dictionaries in
`HayatarKeyboard/Dictionaries/`. After a Hunspell dictionary or fastspell's file format changes:

```sh
bash tool/compile_dictionaries.sh
```

What only Hayatar has (suggestions) is replayed from its own table, against expected results kept in
`reference/keyboard/<run>/hayatar-only/`:

```sh
KEYBOARD=hayatar SCENARIOS=tool/hayatar_scenarios.tsv REFERENCE=hayatar-only bash tool/record_keyboard_scenarios.sh
```

### Swipe typing

```sh
bash tool/measure_swipe_typing.sh                               # iOS English, tracked under reference/
ONLY=deleteAfter bash tool/measure_swipe_typing.sh              # the experiments whose name starts so
KEYBOARD=hayatar EXPERIMENTS=<table> bash tool/measure_swipe_typing.sh
python3 tool/swipe_typing/measure_band.py <screenshot.png> <band top> <band bottom>   # on the builder
```

Each row of `tool/swipe_typing/experiments.tsv` is a list of scripted taps and straight strokes played into one
field; the field's text after every step goes to `results.tsv`, screenshots (and for `video` rows a film with the
band's colour per frame) to `misc/swipe-typing/`. `tool/capture_swipe_typing.sh` films a slide and keeps every frame
as a picture. In `tool/hayatar_scenarios.tsv` a step `slide:<key>-<key>` draws a stroke between two keys.

### Which key a tap goes to

```sh
bash tool/measure_tap_attribution.sh                          # iOS English and iOS Armenian, tracked under reference/
KEYBOARDS=hayatar bash tool/measure_tap_attribution.sh
perl tool/tap_attribution/boundaries.pl <taps.tsv>            # where the answer changes along each scanned line
perl tool/tap_attribution/compare_rules.pl <keys.tsv> <taps.tsv> 1 0   # how well simple rules explain a recording
```

About 37 minutes a keyboard: a scripted tap takes about a second. The app's `-inputStateCaptureTypingReport 1`
reports each typed change and puts the field back, which is what lets the taps go in batches.

**Restart the simulator before a long recording, and after stopping one midway** (`xcrun simctl shutdown` then
`boot` on the builder). After many hours and a few interrupted touch sessions it delivered finger lifts seconds
late, on every keyboard: a 0.7 s hold on delete emptied the field. A stopped driver also leaves its touch session
open and its last taps still land, on the home screen if the app is gone.
