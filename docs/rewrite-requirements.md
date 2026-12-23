# Requirements for the rewritten keyboard

The rewrite replaces KeyboardKit and Hunspell with Hayatar's own code. These are the owner's decisions
so far. They apply to the new keyboard only; the KeyboardKit keyboard is not improved further.

## Rule

The new keyboard matches the iOS Armenian keyboard on the same device in layout, look and typing
behaviour, except for the differences listed under "Intended differences". The iOS side is recorded,
never written from memory: screenshots by `tool/capture_input_states.sh`, behaviour by
`tool/record_keyboard_scenarios.sh` into `reference/keyboard/`.

## iOS versions

The new keyboard matches the iOS 27 keyboard (decided 2026-12-21). It should also run on older iOS versions
where that is possible, and looks the same there: the iOS 27 look, drawn by Hayatar itself, whatever the system
keyboard of that version looks like. The app's minimum is iOS 15 today; a feature of the rewrite that needs a
newer system is raised with the owner before the minimum moves.

## How it is built

The new keyboard is a second keyboard extension beside the KeyboardKit one (decided 2026-12-21), so both can be
captured and measured side by side. When it reaches parity it becomes the shipped keyboard, and the KeyboardKit
extension, KeyboardKit itself and Hunspell are removed.

## Behaviour decided from the first comparison (2026-12-20)

Scenario names are those of `tool/keyboard_scenarios.tsv`.

| Scenario | iOS Armenian | KeyboardKit Hayatar | New keyboard |
|---|---|---|---|
| `spaceThenSpaceSlowly` | two spaces stay two spaces | `։ ` | as iOS: only a quick double tap on space ends the sentence |
| `returnAddsLineInTextView` | capital after a line break | lowercase | as iOS |
| `numbersAndPunctuationStartsOnNumbers` | opens on the numbers page | opens on letters | as iOS |
| `holdDeleteRemovesLettersThenWords` | faster repeat, then whole words | slower | same speed as iOS |
| `capsLockStaysUntilShift` | recording shows shift off | caps lock | caps lock on a double tap of shift |

The iOS recording of `capsLockStaysUntilShift` is not trusted yet: the scripted double tap may not have
registered as one on iOS. Until it is re-recorded, the expected result for that scenario is caps lock.

## Icons

Where the iOS keyboard shows an icon in place of a word, the new keyboard shows the same icon. On iOS
27.2 the return key is an icon for the default type, `.go`, `.search`, `.send`, `.done` and `.continue`.
Which keys carry an icon is read from the iOS captures per state.

## Intended differences

- **Letter size stays as in the KeyboardKit keyboard** (decided 2026-12-21): ten keys per row and rows 54 pt
  apart on a 402 pt wide iPhone, so each letter's touch area is 40.2 × 54 pt. The iOS Armenian keyboard uses
  36 × 43.3 pt (eleven keys per row); iOS English uses 39.3 × 54 pt. Measured from the KeyboardKit keyboard's
  pixels: the drawn key is 34 × 42 pt and capitals are 16.3 to 17 pt tall (iOS Armenian 16.3, iOS English 17.3).
  Key width follows the screen width (ten keys share it); the 6 pt gap and the 54 pt row pitch are the fixed
  parts on this iPhone. Other screen widths and landscape are not measured yet.
- **The keyboard is taller than the iOS Armenian one** as a result (five rows of 54 pt against five of 43.3 pt).
  That is expected.

Everything else matches iOS: key corner radius (8.12 pt on iOS 27.2; KeyboardKit draws about 5 pt), no drop
shadow (KeyboardKit draws a 1 pt one), the gaps between keys,
key and background colours, the popup above a pressed key, haptic feedback, the height of the suggestion bar.
The numbers are in `reference/keyboard/`.

## States iOS takes over

iOS shows its own keyboard in place of Hayatar in secure fields, phone pads, and (while Hayatar declares
`IsASCIICapable` false) number pads and ASCII-only fields. The comparison page marks them. Nothing is
built for those states.

## Testing notes

- iOS places a keyboard extension's view inside the keyboard frame it reports to the app, not at its top: on the
  iPhone 18 Pro the frame is 410 pt tall and Hayatar's view is 318 pt, starting 17 to 18 pt down, with the globe
  and dictation strip below it. No API reports that distance, so the key driver reads it off a screenshot. For
  that to work the keyboard's drawn-keys file must contain at least one key reported as its whole drawn box.

## Measured facts the design must respect

- **The keyboard background is translucent.** Over a white app it is `#E2E3E8`; over a red one (`#FF3B30`) it
  becomes `#F0C6C9`, for the iOS keyboards and for Hayatar alike: the backdrop is drawn by iOS for every keyboard.
  iOS key faces let a little through too (`#FFFFFF` over white, `#FFF5F7` over red). Colours in `reference/` were
  measured over the app's plain background.
- **A held key on iOS 27** shows a small enlarged copy of the key over it, not a tall balloon. Held shift, delete
  and return turn `#C5C5C9` in light appearance. Holding the space bar blanks the keys for moving the caret.
  The numbers are in `reference/keyboard/iphone-18-pro-ios27.2/key-presses-light.tsv`.
- **The band above the keys** is 51 pt tall when suggestions show and 24 pt when they do not. With three
  suggestions the text is `#4A4A4C`, separated by two dividers of 1 × 24 pt in `#D3D4D9`.
- **A field that forces a dark keyboard** in light mode gets `#575757` keys on `#373737`; true dark mode is
  `#444444` on `#202020`.

## How iOS places keys (found while writing the core, 2026-12-23)

These rules reproduce every measured key box of iOS English in portrait and landscape to within a pixel; the core's
`ReferenceLayoutTests` pin them.

- A row starts 3.5 pt from each edge (plus, in landscape, 72.5 pt kept clear on each side). A letter cell is a tenth
  of that row; the drawn key is the cell less 3 pt on each side, with each edge rounded to a pixel.
- A row with fewer keys is centred. iOS Armenian gives every row the width of its widest row (11 keys); Hayatar
  sizes each row by its own count, as the KeyboardKit keyboard does, and never wider than a tenth of the row.
- Shift and delete take 13% of the row when the letters leave that much room, else what is left.
- Bottom row in tenths of the row: 2.5 · 5 · 2.5 in portrait, 2 · 6 · 2 in landscape; an email field splits the
  space bar into space 2.5 · `@` 1.25 · `.` 1.25. iOS 27 Armenian shows no `.com` row in URL fields.
- Return key: blue for every action but default, next and continue. Next and continue share a chevron; go, join and
  route an arrow; search, Google and Yahoo a magnifier.
- A text field that deletes a selected word between two spaces removes one of the spaces as well; the keyboard only
  asks for a delete.

Hayatar's own bottom row keeps the comma and colon keys: page switch 1.5 (1.25 beside a next-keyboard key of 1.25),
comma 1, space the rest, colon 1, return as on iOS.

Not measured, set by estimate in `TypingTiming`: the caps lock double-tap interval (0.35 s), the
sentence-end double-tap interval (0.7 s; the test script's two taps end a sentence on iOS yet do not lock its shift, so
the two differ), and when a held delete turns to whole words (after 20 letters, then every 0.3 s). The recorded
hold of 1 s then 2 s removing 22 letters fits a 0.5 s delay and 0.1 s repeat exactly.

The core has no iPad metrics yet: the iPad capture holds iOS English only, and its rows differ from the phone's.
Two touches that overlap type in the order they went down; iOS was not recorded doing this.

## Suggestions (2026-12-23)

The new keyboard takes suggestions from fastspell; iOS Armenian offers none, so there is no iOS behaviour to match
beyond the band's look, which follows iOS English (51 pt band, two 1 × 24 pt dividers, text `#4A4A4C`; in dark
`#A2A2A2` on dividers `#313133`). With suggestions switched off the band is 24 pt, as iOS Armenian's.

- Left slot: the typed word, in «quotes» when the dictionary does not know it. Then the dictionary's two best.
- Candidates take the typed word's capitals; «եւ» is looked up as «և» and written back as two letters when the
  setting asks.
- Tapping a suggestion replaces the word before the caret and adds a space. Nothing is corrected on its own.
- The dictionary is asked off the main thread and only the latest question is answered.

## Animation and visuals are measured too (owner, 2026-12-23)

Hayatar aims to match the native keyboard in how things look while they move, as well as in where they end.
Before a moving part is built, the native keyboard is recorded doing it and the recording is measured:
what is drawn in each frame, how long each change takes and how it eases. This covers space-bar caret mode
(the keys fading out, the caret following the finger, the keys returning), the popup above a pressed key, the
alternatives menu appearing, the pressed look of keys, and the change between letters, numbers and symbols.
Still pictures of the end states are not enough for these.

## Space-bar caret mode (measured 2026-12-23)

Holding the space bar blanks the keys and the finger then moves the caret. Recorded on the iOS Armenian and iOS
English keyboards of iOS 27.2 (iPhone 18 Pro simulator) by `tool/measure_caret_mode.sh`: every row of
`tool/caret_mode/experiments.tsv` is one scripted touch, filmed and measured frame by frame. The tables are in
`reference/keyboard/iphone-18-pro-ios27.2/<keyboard>/caret-mode-<appearance>/` (`summary.tsv`, and per experiment
`frames.tsv` and `steps.tsv`). Experiment names below are those of the table.

How sure each number is: colours come from screenshots and are exact. Times come from a screen recording and are
bounded by its frames (about 0.017 s each); a time between two drawn events also carries the unknown delay between a
touch and its drawing. Scripted touches last somewhat longer than asked (a 0.25 s hold showed as 0.28 s pressed), so
scripted durations compare keyboards with each other better than they give absolute times. Positions are the caret's
drawn left edge, to a third of a point. Nothing here was measured with a real finger or on a device.

### When it starts

- The space bar looks pressed (`#C6C5CA` in the recording) for 0.39 s (38 recordings: 0.36 to 0.42), then the mode
  starts. Scripted holds agree only roughly: on iOS Armenian a hold asked to last 0.35 s typed a space and one of
  0.37 s started the mode (`holdTimes`, twice), on iOS English the flip was between 0.37 and 0.39 s; but the same
  table on Hayatar flipped at three different places in three runs, so a scripted hold is good to several
  hundredths of a second at best and the recording is the better measure.
- Moving the finger does not start it sooner; only the time counts.
- A finger that has gone too far by then never starts it and types a space when it lifts, however long it stays down:
  strokes of even speed from the press started the mode at 45 pt in 1 s and not at 50 pt in 1 s
  (`dragFromPress…`), which puts the limit between 17.5 and 20.5 pt at the moment the delay passes. Whether a finger
  that went further and came back still starts it was not measured (the script draws one straight stroke).
- Travel before the start is dropped: the caret follows the finger from where it is when the mode starts.

### What is drawn

- Every label fades out; every key keeps its box and takes one face colour, the blue return key included:
  `#F2F2F7` in light (from `#FFFFFF`), `#363636` in dark (from `#444444`), `#4A4A4A` for a field that forces a dark
  keyboard in light mode (from `#575757`). The background does not change. Nothing else is drawn on the keyboard;
  the globe and dictation buttons below it stay.
- The space bar drops its pressed look in the same frame the fade begins.
- The fades are best fitted by Core Animation's default curve: 0.215 s out and 0.235 s in (median of 24 recordings
  each; an ease-out of 0.16 to 0.175 s fits the fade out equally well, so the curve is the less certain part).
- iOS draws its caret thicker with a soft glow while the mode lasts and lets it float between letters; on lift it
  settles on the nearest position. That caret belongs to the text field, not to the keyboard.

### How the caret moves

- One point of caret per point of finger at slow speeds, sideways and up or down: 60 pt of finger in 2 s moved the
  caret 60.7 pt, 120 pt in 4 s moved it 122 pt.
- Faster strokes move it further. Caret travel for a 60 pt stroke of even speed:

  | finger speed, pt/s | 30 | 60 | 90 | 120 | 180 | 240 | 400 | 750 |
  |---|---|---|---|---|---|---|---|---|
  | caret travel, pt | 60.7 | 62.7 | 61.3 | 70.3 | 92.7 | 102.0 | 112.7 | 143 or more |
  | gain | 1.0 | 1.0 | 1.0 | 1.2 | 1.55 | 1.7 | 1.9 | 2.4 or more |

  The last stroke ran into the start of the line, so its gain is a lower bound. The speeds are the script's; the
  finger's speed at each moment was not observed.
- Vertical travel moves the caret to other lines in a text view (60 pt up from the third line reached the first) and
  does nothing in a one-line field. It keeps working when the finger leaves the keyboard (`dragUpOutOfKeyboard`).
- At the left edge of a line the floating caret stops (4 pt past the text); right of the text's end it floats on
  into the empty part of the line and returns to the end on lift. Whether overshoot has to be travelled back was not
  measured.
- With a word selected, the caret starts from the start of the selection and the selection is dropped.

### How it ends

- Lifting ends it. No space is typed, whether the finger moved or not.
- After a stroke the keys return at once (the fade in begins 0.05 to 0.17 s after the lift).
- After a lift with little or no travel the keys stay blank for 0.5 s more (0.51 to 0.56 s) and then fade in:
  12 pt of travel stayed blank, 20 pt returned at once. A finger that comes down in that half second goes on in
  caret mode, on any key: it types nothing (`holdThenTapSoon`) and moves the caret from the first point of travel
  (`holdThenSwipeSoon`); its lift starts another half second.
- Strokes of 120 pt/s and faster also left the keys blank for the half second, though they moved the caret. Slower
  ones returned at once. What iOS decides this by is not known.
- One recording of a 0.45 s hold left iOS in caret mode for 4.7 s, swallowing two taps. It did not happen again in
  the later holds that lifted just after the mode began (`holdTimes`) and is treated as a lost touch of the script.

### Not measurable here

Haptics and sounds: the simulator plays neither, so whether iOS ticks when the mode starts is unknown. A second
finger: the script has one. Both need a look on a device.

### What Hayatar does

The rules are in the core (`TypingSession`, `CaretDrag`, numbers in `TypingTiming` and `CaretModeMetrics`), pinned
by `CaretModeTests`; the extension draws the blank keys and feeds finger travel.

- Starts 0.38 s after the press, which shows the space bar pressed for 0.39 s in the same recording as iOS shows
  it, unless the finger is more than 18 pt from its press at that moment.
- Same colours, same fade (0.25 s, default curve: the recorded fades then last as long as iOS's), same half second
  of blank keys after a lift under 16 pt of travel, same handling of a finger that comes down in it.
- The gain table above, read by the speed between two touch events.
- With a selection the caret is moved from the selection's start, as iOS does (the field itself counts from its end).
- While the finger moves, the field's text is not read and no suggestions are asked for: reading it for every touch
  event delayed the touches by half their duration. The session's own copy of the text is used instead.

Differences from iOS, all following from the one call a keyboard extension has for this
(`adjustTextPosition(byCharacterOffset:)`):

- **The caret steps by characters.** One character per 8 pt of caret travel, the average width of Armenian letters in
  a field's 17 pt text (72 pt for 9 letters; Latin text measured 7.6 to 8.8). In a field with larger or smaller text
  the caret runs ahead of or behind the finger. iOS knows the letters' positions; an extension does not.
- **Vertical travel does nothing.** There is no call to move by lines. The caret crosses line ends by horizontal
  travel only.
- **No floating caret and no glow**: the field draws its ordinary caret.
- **Past an end of the text** extra travel is dropped, and turning back moves the caret at once.
- Fast strokes return the keys at once; iOS keeps them blank half a second.
- A second finger is ignored while the caret is being moved. No haptic is played when the mode starts.

## Which key a tap goes to (measured 2026-12-23)

Recorded with `tool/measure_tap_attribution.sh`: scripted taps every 4 pt along the middle of each row and every 3 pt
down three columns, on keys, in the gaps and in the margins, with the field holding a single space (the start of a
word). Tables: `reference/keyboard/iphone-18-pro-ios27.2/<keyboard>/tap-attribution/` (`keys.tsv`, `taps.tsv`).
A scripted tap registers about a point right of where it is aimed, and boundaries are known to the probe's step.

- **No tap between the keys is lost on iOS.** Every point from 5 pt above the top row down to the bottom of the
  last row types something; the gaps and the margins beside shorter rows belong to a key.
- **iOS Armenian decides by position alone.** Within a row the boundary between two keys is the middle of the gap.
  Between rows, and beside a shorter row, the key whose centre is nearest wins: at a column under the gap between
  two top-row keys, the second row gives way to the third 5 pt above the row's edge, because the third row's key
  is centred there. A wide key counts along its whole width. The rule in the core (`TapAttribution`: nearest key
  core) names the key iOS Armenian chose for 98% of 717 taps, the rest within a step of a boundary.
- **iOS English also weighs what is likely to be typed.** At the start of a word it gave `t` 46 pt of its row
  (its share is 39.5), took `w` 9 pt into the drawn face of `q`, `c` 7 pt into `x`, `h` and `b` 5 pt into `j` and
  `n`, and the space bar 6 pt into return. Elsewhere it follows the same positions. iOS Armenian shows none of
  this. Hayatar follows position alone, as iOS Armenian does; weighing likely letters would need next-letter odds
  from the dictionary and is not built.
- **In a keyboard extension a touch on a fully transparent part of the view is never delivered.** The rewritten
  keyboard's view therefore carries an all but invisible background; without it, taps in the gaps typed nothing.
