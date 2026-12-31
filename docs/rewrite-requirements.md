# Requirements for the rewritten keyboard

The rewrite replaces the third-party keyboard package and Hunspell with Hayatar's own code. These are the owner's decisions
so far. They apply to the new keyboard only; the earlier keyboard is not improved further.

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

The new keyboard is a second keyboard extension beside the earlier one (decided 2026-12-21), so both can be
captured and measured side by side. When it reaches parity it becomes the shipped keyboard, and the earlier
extension, the package it was built on and Hunspell are removed.

## Behaviour decided from the first comparison (2026-12-20)

Scenario names are those of `tool/keyboard_scenarios.tsv`.

| Scenario | iOS Armenian | Earlier Hayatar | New keyboard |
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

- **Letter size stays as in the earlier keyboard** (decided 2026-12-21): ten keys per row and rows 54 pt
  apart on a 402 pt wide iPhone, so each letter's touch area is 40.2 × 54 pt. The iOS Armenian keyboard uses
  36 × 43.3 pt (eleven keys per row); iOS English uses 39.3 × 54 pt. Measured from the earlier keyboard's
  pixels: the drawn key is 34 × 42 pt and capitals are 16.3 to 17 pt tall (iOS Armenian 16.3, iOS English 17.3).
  Key width follows the screen width (ten keys share it); the 6 pt gap and the 54 pt row pitch are the fixed
  parts on this iPhone. Other screen widths and landscape are not measured yet.
- **The keyboard is taller than the iOS Armenian one** as a result (five rows of 54 pt against five of 43.3 pt).
  That is expected.

Everything else matches iOS: key corner radius (8.12 pt on iOS 27.2; the earlier keyboard drew about 5 pt), no drop
shadow (the earlier keyboard drew a 1 pt one), the gaps between keys,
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

- **The keyboard background is translucent, and iOS's keys, text and dividers are drawn translucent over it**
  (measured over plain and coloured apps, 2026-12-25). iOS draws a blurred, dimmed backdrop behind every keyboard,
  Hayatar's included: over a white app `#E2E3E8`, a red one (`#FF3B30`) `#F0C6C9`, a black one `#C1C3C7`; in dark
  `#373737`, `#591C18` and `#202020`. Whatever the extension leaves clear shows it, so Hayatar's standard theme
  leaves its background clear (the keyboard view keeps 0.1 % of any background, only so that touches between the
  keys arrive) and paints its surfaces as a colour at an opacity over the backdrop. Plain alpha is all an extension
  can blend with it: a blend mode (`compositingFilter`) drew flat, and a visual-effect view inside the extension would
  meet the same boundary.
  Colours in `reference/` were measured over the app's plain background; its `over-backdrops.tsv` holds the
  coloured ones, captured with `BACKDROP=bars` and with plain colours (`tool/capture_input_states.sh`,
  `tool/capture_key_presses.sh`).
- **The standard theme's surfaces, fitted to iOS** over a white app, a black one and up to six colours (worst channel
  difference from iOS in 1/255, over a plain app / over colour; `ReferenceLayoutTests` pins each from
  `over-backdrops.tsv`):

  | Surface | Light | Dark |
  | --- | --- | --- |
  | Key face | white at 86 %, 4 / 14 | white at 16 %, 0 / 4 |
  | Held key (shift, return) | black at 12.5 %, 2 / 2 | white at 44 %, 0 / 1 |
  | Blank keys of caret mode | white at 44.5 %, 5 / 8 | white at 9.5 %, 1 / 3 |
  | Suggestion text | black at 67.5 %, 1 / 0 | white at 58.5 %, 0 / 0 |
  | Suggestion dividers | black at 6.5 %, 1 / 1 | `#525258` at 33 %, 1 / 0 |
  | Language mark «Ա», over the space bar's face (`language-mark.tsv`, `LanguageMarkTests`) | black at 20 %, 0 / 0 | white at 30 %, 1 / 0 |
  | Disabled return key | `#C0C1C5`, opaque: one backdrop | `#797979`, opaque: one backdrop |
  | Popup and alternatives menu | `#FFFFFF`, opaque | `#444444`, opaque |
  | Slide highlight | `#EBEDF0`, opaque: one backdrop | `#737373`, opaque: one backdrop |

  Light keys are worst over yellow and cyan: iOS brightens the backdrop there (by about 51/255) rather than covering
  it, which alpha cannot do. iOS's held keys in dark are `#828282` over a black app and `#8F8F8F` over a white one;
  the palettes before 2026-12-25 had `#6B6B6B` and `#7A7A7A`, and `#3A3A3C` for the disabled return key that
  `reference/` measures at `#797979`. iOS's popup is tinted too (`#FFFAFB` light and `#7B5C5A` dark over red), but
  it covers keys, so Hayatar's stays opaque: a translucent one would show the keys under it unblurred. Letters,
  symbols, the return key's blue and the slide's likeliest word stay opaque, as iOS's are.
- **A held key on iOS 27** shows a small enlarged copy of the key over it, not a tall balloon. Held shift, delete
  and return turn `#C5C5C9` in light appearance. Holding the space bar blanks the keys for moving the caret.
  The numbers are in `reference/keyboard/iphone-18-pro-ios27.2/key-presses-light.tsv`.
- **The band above the keys** is 51 pt tall when suggestions show and 24 pt when they do not. With three
  suggestions the text is `#4A4A4C`, separated by two dividers of 1 × 24 pt in `#D3D4D9`.
- **A field that forces a dark keyboard** in light mode gets iOS's dark keyboard over a white app: `#575757` keys
  on `#373737`, where dark mode over a black app is `#444444` on `#202020`. Both are white at 16 % over the dark
  backdrop, so one dark palette serves both; the keyboard is dark when its traits are (a field that asks for dark
  makes them dark) or the field asks for it.

## How iOS places keys (found while writing the core, 2026-12-23)

These rules reproduce every measured key box of iOS English in portrait and landscape to within a pixel; the core's
`ReferenceLayoutTests` pin them.

- A row starts 3.5 pt from each edge (plus, in landscape, 72.5 pt kept clear on each side). A letter cell is a tenth
  of that row; the drawn key is the cell less 3 pt on each side, with each edge rounded to a pixel.
- A row with fewer keys is centred. iOS Armenian gives every row the width of its widest row (11 keys); Hayatar
  sizes each row by its own count, as the earlier keyboard did, and never wider than a tenth of the row.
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
- Candidates take the typed word's capitals. The typed word is looked up in the dictionary's spelling: «եւ» as «և»
  in a reformed dictionary, «և» as «եւ» in a classical one. A reformed dictionary's «և» is written back as two
  letters when the setting asks; a classical dictionary's words already have them.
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

Haptics and sounds: the simulator plays neither, so whether iOS ticks when the mode starts is unknown; that needs a
look on a device. What a second finger does is in the next section.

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
- A second finger is ignored while the caret is being moved (the next section says why). No haptic is played when
  the mode starts.

## Selecting in caret mode (measured 2026-12-27)

While a finger moves the caret from the space bar, a second finger on the keyboard makes the caret's travel select.
Recorded on the iOS Armenian keyboard of iOS 27.2 (iPhone 18 Pro simulator) by `tool/measure_caret_selection.sh`: every
row of `tool/caret_selection/experiments.tsv` is one scripted touch of two fingers, during which the app reports the
field's selection at every change. Tables: `reference/keyboard/iphone-18-pro-ios27.2/armenian/caret-selection/`
(`summary.tsv`, and per experiment `selection.tsv`). Experiment names below are those of the table. Selections are
written start+length in UTF-16 units; the recorded text has its caret at 55 and its second line from 42.

The second finger is scripted by `tool/touch_injector`, which sends touches the way Simulator.app sends the mouse:
Xcode's interaction tools put every finger of a gesture down at the same moment, and two fingers down together type
instead (`secondFingerBeforeTheMode`). Nothing here was done with real fingers or on a device.

### What iOS does

- **A second finger going down starts it**, on any key (a letter, the space bar, return, delete: `tapOn…`) and types or
  deletes nothing. It need not lift: travel selects while it is still down (`secondFingerHeld`). A touch above the
  keyboard does nothing (`tapAboveKeyboard`).
- **The caret's place at that moment is where the selection starts**, whether the caret had moved before
  (`tapThenLeft`), was moving (`tapWhileMoving`) or had not moved yet (`tapBeforeMoving`).
- **The selection only grows.** It spans the furthest the caret has been either way since. Travel back over it takes
  nothing out (`tapThenLeftRightLeft`: 43+6 stayed through 20 pt of travel back and grew again only past 43), and travel
  back past where it started widens the other end (`tapThenLeftThenRightPastAnchor`: 43+6 became 43+12 once the finger
  had come back the 40 pt it went; `tapThenRightThenLeftPastAnchor` the same the other way).
- The caret selects at the pace it moves at: the same steps for the same travel, the same gain for fast strokes
  (`tapThenFastLeft`), whole emoji (`acrossEmoji`), stopping at the start of the line (`tapThenLeft` stopped at 42) and
  of the text (`tapThenLeftPastTextStart`).
- Travel up or down selects by lines in a text view (`tapThenUp`: 49+0 became 7+42; `tapThenDown`), and growing only
  holds there too (`tapThenUpThenDown`).
- **Further fingers change nothing**: a second and a third tap leave the selection and where it started
  (`twoTapsApart`, `threeTapsApart`), and two or three quick taps select as one does, no word or sentence
  (`doubleTap`, `tripleTap`). The second finger's own travel moves nothing (`secondFingerDrags`).
- A second finger with no travel after it selects nothing (`tapThenLift`, `doubleTapThenLift`).
- **Lifting leaves the selection**, with the field's handles. The keys return as after any caret move (at once after
  travel, in one recording). A key typed then replaces it, delete removes it (`selectThenType`, `selectThenDelete`,
  `selectThenSpace`).
- **Holding the space bar again drops the selection for a caret at its start the moment the keys blank**, 0.39 s
  after the press and before any travel (`selectThenHoldAgainLater`, `selectThenTouchAgainSoon`), as it does for a
  selection made in the field (`withWordSelected`).
- Nothing on the keyboard looks different while selecting: the same blank keys.

Not measurable here: haptics, and anything a real finger does that a script does not.

### Why Hayatar does not do it (owner, 2026-12-27)

A second finger is ignored while the caret is being moved. Selecting was built, recorded against the tables above and
taken out again (commit `f547a92` has it):

- **A keyboard extension has no call that selects.** The one way to make a field show a selection is marked text, the
  provisional text of an input method: the words are deleted and put back with `setMarkedText`, all of them selected.
- **The field goes on taking those words for provisional.** When the selection is tapped away in the field, the next
  key typed replaces them (`selectThenTapInTheTextThenType`: iOS keeps the text, the marked text was replaced). The
  keyboard cannot prevent it: while text is marked the test view sent no `textDidChange` or `selectionDidChange`, and
  the proxy went on reading the old selection, also after `unmarkText` and a caret step either way.
- The field underlines marked text, and the words lose their formatting when put back (a red underlined word beside a
  bold one came back bold): the proxy takes plain strings.
- Other things probing showed: `adjustTextPosition` while text is marked takes the marked text out of the field;
  `unmarkText` keeps the text and collapses the selection; calls made in one turn of the main thread reach the field
  merged (a delete sent with `setMarkedText("")` was lost while the proxy's copy of the text said it happened), which
  other keyboards have measured too and which Flutter hosts answer differently from UIKit ones.

Input methods use marked text for what is being typed, where a replaced or stranded stretch costs a few letters; here
it would hold text the user wrote before.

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

## Word and letter counts from real text (2026-12-24)

Likely-letter weighting, better suggestions and swipe typing all need to know how often words and letters are used,
which the Hunspell dictionaries do not say. `tool/corpus/count_words.py` counts the words of a Wikimedia dump,
`tool/corpus/report_coverage.sh` says how much of that text each compiled dictionary knows, and
`tool/corpus/count_letter_triples.py` turns the known words into the odds of each next letter. Dumps and results stay
under `misc/corpus/` (not tracked); the dumps are `hywiki` and `hywikisource` `-latest-pages-articles.xml.bz2` from
`dumps.wikimedia.org`.

Each dictionary needs text in its own spelling: the two reformed-spelling dictionaries reject the classical and
Western forms that fill Wikisource, and the classical one rejects «և», «նաև» and «վրա» and so knows only half of
Wikipedia. It will need the Western Armenian Wikipedia (`hywwiki`): with its dump at
`misc/hyw-mix/hywwiki-latest-pages-articles.xml.bz2`, `bash tool/corpus/build_hyw_mix.sh` counts it in classical
spelling and compiles `hayatar_hyw`, `wooorm_hyw` with those counts.

Owner's direction (2026-12-24): supplementing the dictionaries with the frequent words they lack comes later, and
ideally ends with one dictionary for `hy` and one for `hyw`.

## Likely-letter weighting (2026-12-24)

Off by default (`favorLikelyLetters` in the shared settings; the toggle is under Behavior in the app). When on, a tap
between two letters leans towards the one more likely to be typed next. The odds come from
`HayatarKeyboard/LetterOdds/hy-letter-triples.tsv`: counts of letter triples over the Armenian Wikipedia words that
`martakert_hyspell` accepts, each word weighted by its use (`tool/corpus/`). The share of a letter is 0.7 of its share
after the last two letters, 0.2 after the last one and 0.1 overall, so no letter is ever ruled out. The table is in
reformed spelling, so the weighting is applied only with a dictionary of reformed spelling
(`SpellCheckDictionary.orthography`).

The rule (`KeyboardLayout.tapBonuses`): each letter key's squared distance is reduced by 2 × 60 × (ln of its share
less the average over the letter keys), so the boundary between two neighbours moves by 60 × ln(ratio of their
shares) ÷ their distance, at most 8 pt. Other keys are not weighed. 60 is the square of a finger's spread of
about 8 pt: with rough English first-letter shares it brings the rule's misses on the iOS English recording from
26 to 19 of 580, the best of the spreads tried; iOS's largest recorded shift was 9 pt. Both numbers are a starting
point and want a try on a phone.

Checked on the simulator (`LIKELY_LETTERS=on tool/measure_tap_attribution.sh`): at the start of a word every
boundary of the four letter rows landed where the rule puts it, to the probe's step, for example «հ»|«յ» from 241
to about 247 and «ա»|«ս» from 43 to about 47.

## Swipe typing (measured 2026-12-24)

Sliding a finger over the letters writes a word. iOS Armenian has no swipe typing, so iOS English 27.2 is the
reference (iPhone 18 Pro simulator). Recorded with `tool/measure_swipe_typing.sh`: every row of
`tool/swipe_typing/experiments.tsv` is a list of scripted touches played into one field, with the field's text read
after each. The table is `reference/keyboard/iphone-18-pro-ios27.2/english/swipe-typing/results.tsv`; experiment
names below are its. Films and screenshots stay under `misc/swipe-typing/`.

How sure each fact is: texts are read from the field and are exact. Colours and sizes come from screenshots and are
exact to a pixel. The device tools draw one straight stroke per touch (a second segment is refused as an invalid
command), at an even speed, and last a little longer than asked, so nothing here says what a path with corners, a
pause or a real finger does. iOS chose the words with its own language model («put», «put her», then «put he put»
once a third word followed): which word a path gives is the recogniser's business and is not compared.

### When a touch becomes a slide

- A stroke that stays on its key types the key. One that ends on the neighbouring key types the neighbour
  (`strokeLengthsIn0.3s`: 10 pt typed «g», 20 to 50 pt typed «h»).
- A longer stroke is a slide. Strokes of 0.3 s from a key's centre: 50 pt typed the neighbour, 52 pt and more wrote
  a word (`strokeLengthsFine`); 0.1 s strokes agree (50 no, 60 yes). Strokes of 1 s became slides at 45 pt already
  (`filmCentre45pt`, and 47 pt from off the centre), and in films of long strokes the band's highlight first shows
  when the finger is 52 to 57 pt from its press, which includes the delay of drawing. So the limit is between 43 and
  52 pt of travel from the press, and quick strokes near it fall on either side. Three quick strokes that began left
  of a key's centre and ended on the neighbour, 55 to 74 pt long, typed the first key's letter (`strokeTravelOrKeys`):
  whether iOS read them as slides that spell one letter is not known.
- Time alone starts nothing: a key without held alternatives that is held a second and then left still starts a
  slide (`filmHoldThenSlide`). A key with held alternatives shows them after its hold delay, and the finger then
  picks one («ę»); a stroke of 2 s from «g» did the same (`strokeLengthsIn2s`).
- A stroke straight up from a key stays with the key for 40 pt, into the row above (`strokeUpwards`); the same
  travel sideways gives the neighbour. Hayatar gives the key under the finger in both directions.
- A slide may also start on the space bar, on shift (the word is then capitalised) and on delete (nothing is
  deleted), and a stroke from the «123» key to a letter types the digit over it (`slideFrom…`).
- A slide may end on any key or in the band and is written (`slideEnding…`). One that ended 72 pt above the keyboard
  wrote nothing (`slideEndingAboveTheKeyboard`); where between the two the line is was not measured.

### What is drawn

- Nothing changes in the key area: no trail and no popup along the way. The enlarged copy of the first key shows at
  the press and goes when the slide starts.
- The band shows three candidates while the finger moves, rewritten as it goes, with no dividers. The middle one is
  the likeliest, on a highlight that fills the middle third of the band: 134 × 38 pt in the 51 pt band, ends rounded
  like a capsule, `#EBEDF0` on the `#E2E3E8` background with text `#2C2E31` in light; `#737373` on `#202020` with text
  `#FFFFFF` in dark. The side candidates keep the band's text colour (`#4A4A4C`, `#A2A2A2`). Measured with
  `tool/swipe_typing/measure_band.py` on screenshots taken during a 4 s slide (`bandWhileSliding`).
- After the lift the highlight goes and the band offers three other words with its usual dividers; the word that was
  written is not among them.
- A field that forces a dark keyboard in light mode was not recorded.

### What is written

- The word, with no space after it. A space comes before it when the caret follows a letter, a digit, a full stop,
  comma or closing bracket; none at the start of a line, after a space, after an opening quote or bracket, or after
  a hyphen (`slideAfter…`, `punctuationAfterSlide`, `quotesAndBracketsAfterSlide`, `hyphenThenSlide`).
- What is tapped next: a letter, a digit or an opening quote or bracket gets a space before it («put a», «put 1»,
  «put “», «put (»); a full stop, comma, question mark, closing bracket or hyphen joins the word. The space bar types
  its one space (`tapAfterSlide`, `digitAfterSlide`, `spaceAfterSlide`).
- With text right after the caret the word is parted from it by a space as well, and the caret stays at the end of
  the word, before that space (`slideAtStartOfDocument`, `slideInsideWord`). A selection is replaced
  (`slideOverSelection`).
- Capitals: a capital at the start of a sentence, also right after a full stop with no space yet («Hello there.» then
  a slide gave «Hello there. Put»); with shift on; every letter in a field of capitals. A field that capitalises
  words got «Put her», the second word lowercase. Shift switched off at a sentence start gives lowercase. Caps lock
  could not be recorded: the scripted double tap on shift does not lock it on iOS (as in `capsLockStaysUntilShift`).
- Delete right after a slide takes the whole word and leaves the space before it; the next delete takes one
  character. Only the last slid word is taken whole, and only while nothing else was typed
  (`deleteAfterSlide`, `deleteAfterTwoSlides`, `deleteAfterSlideThenTap`). A word slid in before other text loses one
  letter (`slideAtStartOfDocument`).
- Tapping one of the band's words replaces the slid word and adds a space; a letter typed then needs no second one.
  Delete right after takes that word and its space together (`bandAfterSlide…`, `candidateThenDelete`).

### Not measurable here

Paths with corners, pauses and holding still at the end (one straight stroke per touch); haptics and sounds; a
second finger; caps lock; the apostrophe (the screen tree gives its key no name).

### What Hayatar does

The rules are in the core (`TypingSession`, `SwipeTyping.swift`, numbers in `SwipeMetrics`), pinned by
`SwipeTypingTests`. The session collects the path and hands the shell a `SwipeRequest` in its outcome; the shell asks
`fastspell_swipe` on the dictionary's queue (`SpellChecker.read`) with the letter keys of the layout on screen and
gives the answer to `TypingSession.receive`. Candidates are asked for again every 12 pt of path while the finger
moves, and once more for the word when it lifts; only the latest of the former is read, the latter always.
What the band shows is the session's decision alone (`KeyOutcome.band`): a slide's candidates, its alternatives, or
the dictionary's suggestions for the word before the caret.

- A slide starts 45 pt from the press, on a letter key of the letters page. Short of that the finger taps or slips
  onto the neighbour as before, and held alternatives appear as before.
- Spaces, capitals, delete, the band during and after, and the alternatives follow the measurements above. Caps lock
  capitalises every letter, as a field of capitals does on iOS.
- A slide whose last point is above the keyboard's top is dropped. A path the dictionary reads as nothing writes
  nothing. An answer that arrives after the text changed is dropped.
- Swipe typing is a setting (`enableSwipeTyping`, on by default, "Slide to type" under Behavior). It needs a
  dictionary compiled with word counts: the keyboard asks `fastspell_frequency` for «և» in reformed spelling and
  «եւ» in classical (`SpellCheckDictionary.Orthography.wordEveryCountedDictionaryHas`) and, at 0, leaves slides
  off, which today means `wooorm_hyw`. With suggestions switched off slides still write words; the 24 pt band then
  shows no candidates.
- The setting's effect on a phone: `tool/hayatar_scenarios.tsv` holds the slides a straight stroke can make, with
  expected results in `reference/keyboard/<run>/hayatar-only/`.

Differences from iOS:

- **Slides start on letter keys only.** iOS also starts them on the space bar, shift and delete. On Hayatar the
  space bar is for the caret, and delete acts at the press.
- **A stroke straight up stays with its key on iOS** for 40 pt; Hayatar gives it to the key above once it is nearer.
- **A second finger ends the slide** and its word is written; iOS was not recorded.
- **No haptic or sound** when a slide starts or its word lands, beyond the click of the press.
- Which word a path gives, and that iOS may rewrite the previous word when the next arrives.
- The band's text is 16 pt as for suggestions; iOS's size was not measured.

## The switch-over (owner, 2026-12-24)

The earlier extension is removed, with the third-party keyboard package it was built on, the vendored Hunspell and the
benchmarks that ran them. The rewritten extension (`HayatarKeyboard`) is the keyboard now and took the old
one's bundle identifier (`dev.fperson.hayatar.Armenian`) and its name in the keyboard list ("Armenian"), so a
keyboard a person had switched on stays switched on after the update. Where this document says "the new
keyboard" or "the earlier keyboard", it describes the time before; the measurements of the old keyboard
(its key sizes, its tap boundaries, its 41 ms per key and 43 MB) stay as the record of what was replaced.

Not yet at parity when the old extension went: sizes for iPad (the keyboard uses the phone's there), the menu of
a long press on the globe key, and anything only a phone shows (haptics, the memory limit, curved slides).

## The band's height and the keyboard's start (2026-12-24)

- **iOS draws an 18 pt strip above a keyboard extension's view**, inside the keyboard's frame (measured on iOS
  27.2: the frame starts 18 pt above the extension's view; the extension cannot see or draw in it, and nothing it
  can read at run time tells it the strip is there). With a 51 pt band of its own Hayatar's keys began 70 pt below
  the keyboard's top edge, where iOS English's begin 52 pt below.
- **The band is only as tall as a line of suggestions needs** (owner, 2026-12-24): 24 pt with suggestions, 6 pt
  without. The suggestions are the system font at 17 pt, as on iOS English.
- **The suggestion bar's height is the user's choice: compact 24 pt, medium 32 pt (default), tall 42 pt**
  (owner, 2026-12-26: "as small as possible" must be available, the default "a bit taller", and it "doesn't have
  to be fully centered, but it has to look good"). Text, slide highlight and dividers fill the top 24 pt of the
  bar and are centred there; a taller bar adds room below them. Where iOS draws its 18 pt strip above the view
  that room balances it: at 42 pt the suggestions are centred between the keyboard's top edge and the keys. The
  strip itself cannot be drawn in: it is outside the extension's process (its window is exactly its view, and
  drawing above the view with clipping off in every ancestor shows nothing).
- **Key size is the user's choice: standard (default, iOS English's 54 pt rows and 43 pt keys) or compact (iOS
  Armenian's, 43.2 pt rows and 37 pt keys; 32 and 27 pt in landscape)** (owner, 2026-12-26). Width is unchanged:
  ten keys share the row in both.
- **The popup over a pressed top-row key** has no room above the keys any more and cannot leave the view: it comes
  down onto the upper part of its key, a little smaller. The alternatives menu of a top-row key does the same.
- **Reading `textDocumentProxy.documentIdentifier` stops the extension when the field is not connected yet**,
  which it is not for a moment when the keyboard starts: the property is declared as never nil and is nil. All 25
  crashes recorded in the simulator between 22 and 24 December were this; iOS then shows nothing or its own
  keyboard. It is read through `documentIdentifierIfKnown` now.
- **The keys are drawn before anything slow**: the settings kept on the device are read first; the settings in
  iCloud (asking takes about 0.3 s) and the dictionary (0.1 s) follow from a background queue. On a simulator
  that had finished starting, the keys were there within half a second of the keyboard sliding up.

## The trail behind a sliding finger (owner, 2026-12-24)

A slide leaves a line that fades behind the finger, as the owner sees on iOS on a phone. In the simulator iOS
English drew none for a scripted stroke (the earlier note above), so nothing of iOS's trail could be measured:
Hayatar's is chosen by eye (`SwipeTrail`: 8 pt wide at the finger thinning to 2 pt, grey, gone after 0.55 s) and
wants comparing with a screen recording from a phone. It is drawn as one ribbon cut across into bands of falling
opacity that share their edges; strokes laid end to end overlapped at their joins and showed as dots.

## The «ու» key (owner, 2026-12-25)

A setting, off by default ("«ու» key in place of «ւ»"), turns the key every letter layout shows as «ւ» into an «ու»
key, in the same place and size (`VyunKey`; HM QWERTY's two «ւ» keys both turn).

- **A tap types «ու»**; under shift «Ու», and shift then goes off as after any letter; under caps lock «ՈՒ».
  Caps lock capitalises every letter a key types, as it does a slid word. «և», whose capital is two letters, shows
  and types «Եւ» under shift and «ԵՒ» under caps lock, on its own key and where a held key offers it (owner,
  2026-12-29: "in uppercase «և» isn't «Եւ» but should be"; iOS Armenian's key shows «Եւ» too). It stayed «և» before.
- **Held, it offers «ու», «ւ», «եւ», «աւ», «իւ», «ըւ»**, so the bare letter stays one hold away; under caps lock
  «ՈՒ», «Ւ», «ԵՒ», «ԱՒ», «ԻՒ», «ԸՒ». With the setting off the «ւ» key keeps «ւ», «ու», «եւ», «աւ», «իւ», «ըւ». It
  shows no hint.
- **Its face is drawn at letter size**, as every character key's is; only a page key's «123», «ԱԲԳ», «#+=» is drawn
  smaller. At 23 pt «ու» measures 21.3 pt, «Ու» 25.2 and «ՈՒ» 23.5 (SF Armenian); the typewriter layout's 13-key
  row gives the key 18 pt on a 320 pt wide phone, 22 on 375, 24.7 on 402 and 27.3 on 440, so there the face runs
  into the gaps beside it on narrower phones, as «փ» (19.7) already does on the narrowest.
- **In a slide it is the letter «ւ»**: the dictionary reads one letter per key and «ո» has a key of its own, so a
  path over it spells as it did over the «ւ» key, and a slide may start on it.
- **Likely-letter weighting leaves it alone**: the letter odds know «ւ», not «ու», so its boundaries never move.

## The dictionary moves to Hayatar (mix) once (owner, 2026-12-25)

Every install is moved onto Hayatar (mix) one time; after that the choice is the person's and is never changed
again (`DictionaryOverride`).

- **Who moves**: an install on Armenian Spell Checker Dictionary, Hyspell by martakert or a dictionary no longer
  shipped. One on wooorm's classical dictionary stays: the reformed mix would correct classical spelling. A fresh
  install is only marked.
- **When**: the first time the keyboard or the app opens the settings after the update, whichever comes first,
  before anything is read or written (the capture launch arguments included). A marker in the app group's store
  (`hasAppliedDictionaryOverride`, not a setting) records it, so "reset to defaults" and syncing leave it alone.
- **With iCloud sync on**: the keyboard cannot reach iCloud, so it moves only the device's copy; the app moves
  iCloud's copy too and marks it there. The app's fetch from iCloud therefore cannot bring the old dictionary
  back, and a device updated later sees iCloud's marker and keeps a dictionary picked since. Until that device's
  app opens, its keyboard uses the mix. iCloud's marker reaches another device only when iCloud delivers it: an
  app opened there before that moves iCloud's copy again, over a pick made in between.
- **The rule is fixed once it has run**: moving the classical installs to a classical mix later is one line in
  `DictionaryOverride.dictionary(replacing:)` only if it ships with this marker; after that it needs a marker
  of its own.

## Themes (owner, 2026-12-25; keys only since 2026-12-26)

A setting, "Theme" under Appearance, picks the colours of the keys: Default, Brown, Dark red, Teal, Pink, Carrot,
or one of the six painted from Martiros Saryan's flag (below)
(`KeyboardTheme`; stored as `keyboardTheme`, and a value this version does not know reads as Default).

- **Default is iOS's look**, measured: light or dark, where a dark keyboard that a field asks for in a light app is
  the dark palette over a lighter backdrop. Its keys, text and dividers are translucent over the backdrop iOS draws
  for every keyboard (the table under "Measured facts").
- **A theme colours the keys and nothing else** (owner, 2026-12-26: "on this iOS version the background is fully
  controlled by iOS. It should only color the keys"). The keyboard's background is clear in every theme (the view
  paints 0.1 % of white, only so that iOS delivers touches in the gaps between keys), so iOS's backdrop shows
  behind and between the keys and joins the strips iOS draws around the extension's view. What lies on the
  backdrop (suggestions, their dividers, the slide highlight and its word, the slide trail) keeps Default's
  colours for the appearance, which are the ones measured to read there.
- **A theme's keys look the same in light and dark** and are opaque. Each of the first five has four tones of one
  family: the keys, a lighter tone for a held key and the popup, a pale one for letters and the return key, and a
  deep one for the return key's symbol.

| Role | Brown | Dark red | Teal | Pink | Carrot |
| --- | --- | --- | --- | --- | --- |
| return key's symbol | `#2E1F16` | `#2A0A0F` | `#042F2E` | `#3D0A26` | `#3A1503` |
| key face, blank keys of caret mode | `#5A3D2B` | `#621923` | `#0B514B` | `#7F1552` | `#7A3306` |
| held key, disabled return key, popup and alternatives menu | `#8A664E` | `#98404B` | `#147E74` | `#BA3A82` | `#B5540F` |
| letters and symbols, return key, selected alternative | `#FBF3EA` | `#FDEEEF` | `#EEFDF9` | `#FFF0F7` | `#FFF3E8` |
| language mark on the space bar: the letters' tone at 30 % | `#FBF3EA` | `#FDEEEF` | `#EEFDF9` | `#FFF0F7` | `#FFF3E8` |

**Saryan's flag gives six more** (owner, 2026-12-28): Red, Orange, Yellow, Green, Blue and Violet, the six stripes of
the rainbow flag Martiros Saryan painted for the Republic in 1919, the flag behind the keyboard on the app's icon. The
owner: "take all red stripe's pixels, and derive one color from it. even better would be to derive something like key
from darker while enter from brighter". The names are the painter's own, from his note on the sheet.

- Every pixel of the cloth in the watercolour (`misc/flag-themes/source/saryan-1919.png`, the owner's scan) belongs to
  the stripe its hue falls in. **The keys are the median colour of the stripe's darkest tenth, the return key the
  median of its brightest tenth.** `python3 -I tool/flag_themes/build_saryan_preview.py` samples the painting, derives
  every tone below, checks them and writes the page `misc/flag-themes/saryan.html`.
- Letters are a pale or a deep tone of the stripe's hue, whichever reads better on the key: deep on Yellow, pale on the
  rest. The return key's symbol is chosen the same way against the return key.
- A painted shade on which neither tone reaches 4.5 for letters and 3 for hints is moved to the nearest tone of its hue
  where one does (marked ≈): the middle of the brightness range carries neither pale nor deep letters.
- A held key moves away from the letters (darker under pale letters, paler under deep ones), 1.7 from the resting key.
  The popup is the keys' own tone, but Red's, which is its return key's: its keys are within 1.22 of a dark backdrop.
  A disabled return key is the held tone where the return key's symbol reads on it, else halfway from the return key
  back to the keys.
- The return key takes its brighter shade in every field, where iOS and the other themes draw a return key that asks
  for no action as a function key (`plainReturnFace`, `plainReturnGlyph`: the keys' own face and letters in the other
  themes). Held, it takes the held tone like any function key.
- The chosen alternative in a held key's menu, and the chosen skin tone, are the letters' tone under a letter in the
  keys' tone (`selectedFace`, `selectedGlyph`; in the other themes these equal the return key and its symbol, in Default
  iOS's blue under white). A return key a shade from the keys could not mark the choice.

| Role | Red | Orange | Yellow | Green | Blue | Violet |
| --- | --- | --- | --- | --- | --- | --- |
| stripe's darkest tenth, median | `#7A2429` | `#B65617` | `#C9A92A` | `#428967` | `#44519C` | `#826383` |
| stripe's brightest tenth, median | `#B05357` | `#E68C15` | `#E8D240` | `#6DC081` | `#7784BA` | `#B295A8` |
| key face, blank keys of caret mode, selected alternative's letter | `#7A2429` | ≈ `#974813` | `#C9A92A` | ≈ `#346D52` | `#44519C` | ≈ `#735774` |
| return key | ≈ `#95464A` | `#E68C15` | `#E8D240` | `#6DC081` | ≈ `#8F9CD3` | ≈ `#BB9EB1` |
| return key's symbol | `#FFF7F8` | `#170D00` | `#171505` | `#0C170F` | `#0F1017` | `#171316` |
| held key | `#361012` | `#612E0C` | `#ECDFAA` | `#224736` | `#29315F` | `#4A384B` |
| disabled return key | `#361012` | `#BE6A14` | `#ECDFAA` | `#50966A` | `#6A76B8` | `#977A92` |
| popup and alternatives menu | `#95464A` | `#974813` | `#C9A92A` | `#346D52` | `#44519C` | `#735774` |
| letters and symbols, selected alternative; the language mark at 30 % | `#FFF7F8` | `#FFFAF7` | `#171303` | `#F7FFFB` | `#F7F8FF` | `#FFF7FF` |

In the first five themes the popup takes the held tone, lighter than the keys: with the keys' own tone a dark theme's popup was as dark as
iOS's dark backdrop (Dark red 1.01 against it) and no different from the keys it covers.

What `KeyboardThemeTests` pins for every theme but Default, in light and in dark:

- Every role off the keys equals Default's for the appearance; every key role differs from it and is the theme's
  tone, the same in both appearances.
- Every key tone has a hue, within 15° to 40° for Brown, 343° to 3° for Dark red, 160° to 180° for Teal, 320° to
  335° for Pink and 18° to 30° for Carrot (more saturated than Brown in the same hues). The painted six: 350° to 360° for
  Red, 20° to 36° for Orange, 45° to 56° for Yellow, 130° to 155° for Green, 225° to 236° for Blue and 294° to 323°
  for Violet.
- WCAG contrast of at least 4.5 for a letter on its key, a symbol on a held function key (function keys share the
  letters' face), the return key's symbol, a suggestion on the band and the likeliest slide word on its highlight.
  Hints (the key's glyph colour at 55 % opacity) need 3: Default's own, over every measured backdrop, are at least
  4.68 light and 3.45 dark. Brown has 3.95, Dark red 4.34, Teal 3.86, Pink 3.65, Carrot 3.67. Default's return key, iOS's blue
  under white, is 4.02. The language mark on the space bar needs iOS's own mark's least over every measured face,
  1.60: Brown 2.23, Dark red 2.26, Teal 2.18, Pink 2.02, Carrot 2.09. On a held space bar it needs Default's own
  least there, 1.51 (iOS's held space bar was not measured): 1.72, 1.82, 1.68, 1.63, 1.64.
- A held key, the popup and the menu's selected alternative stand apart from what surrounds them at least as much
  as Default's least over every measured backdrop: held from resting key 1.63 (Brown 1.91, Dark red 1.88, Teal
  1.86, Pink 1.88, Carrot 1.84), popup from the backdrop 1.22 (least, in dark: 2.32, 1.80, 2.42, 2.28, 2.40),
  selected alternative from the menu 2.42 (4.67, 5.88, 4.70, 4.75, 4.54).
- The painted six, in the order Red, Orange, Yellow, Green, Blue, Violet: letters 9.43, 6.23, 8.13, 5.98, 6.83, 5.98;
  hints 3.92, 3.02, 3.12, 3.00, 3.28, 3.03; the return key's symbol 6.12, 7.43, 11.98, 8.30, 7.11, 7.57; the language
  mark 2.14, 1.86, 1.78, 1.90, 1.99, 1.91 and on a held space bar 2.54, 2.32, 1.92, 2.34, 2.45, 2.35; held from resting
  key 1.70 to 1.71; popup from the backdrop, the least of light and dark, 1.84, 1.84, 1.29, 1.96, 1.65, 1.90; selected
  alternative from the menu 6.12, 6.23, 8.13, 5.98, 6.83, 5.98. Their return key is brighter than their keys.
- In every theme a letter on the popup and the chosen alternative's letter on its cell have 4.5, and a disabled return
  key's symbol, drawn at 50 % (`KeyboardPalette.disabledGlyphOpacity`), shows at least as much as Default's.
- The emoji search field's caret is iOS's blue in every theme (`emojiSearchCaret`): it lies on iOS's field, where the
  earlier themes' pale return-key tone had about 1.1.
- For Default itself: over every measured backdrop its least contrast for a letter on its key, a symbol on a held
  key and a suggestion on the band is iOS's own least, to the 3 % that its 1 to 3/255 differences from iOS move
  it: letters 19.57 against iOS's 19.60 in light and 7.23 against 7.23 in dark, held keys 9.12 against 9.34 and
  3.23 against 3.23, suggestions 5.95 against 5.95 and 5.20 against 5.24, the language mark 1.59 against 1.60 and
  2.07 against 2.09.

The popup's face and shadow are palette roles (Default's shadow is black, the colour Core Animation drew before;
the face is opaque in every theme, since it covers keys). Key pictures are drawn once per colour, its opacity
included, and kept across appearance changes; the cache is emptied when the theme changes, so it holds one theme's
colours at most, as before themes. Emptying it on every palette change instead cost each switch between light and
dark 20 to 58 ms of redrawing in the simulator, against 0.5 to 2 ms with the pictures kept.

Captures: `THEME=brown bash tool/capture_input_states.sh` (or `darkRed`, `teal`, `pink`, `carrot`, `red`, `orange`, `yellow`, `green`, `blue`, `violet`), and the same for `tool/capture_key_presses.sh`; both set
the theme on every run, Default when `THEME` is not given.

### Choosing a theme in the app (owner, 2026-12-29)

The owner: "they see the keyboards in various colors themes, and they can swipe through them. Everything on their
keyboard is the same as they configured ... if it's not their chosen one, there is a button that says Select ... an
infinite scrollable loop ... 2 keyboards, one above the other, one in dark mode, one in bright mode with their
corresponding background as well as a gradient between the background."

- Preferences → Theme opens a screen of pages, one per theme, opened on the chosen one. Swiping sideways goes to the
  next or the previous theme, and the themes are a ring: after the last comes the first (`Theme.following`,
  `Theme.preceding`).
- A page draws the keyboard twice with the keyboard's own view (`KeyboardView`, compiled into the app too): light
  above, dark below, each as it opens on an empty field with the user's layout, key size, hints, emoji key, comma and
  colon keys, autocapitalisation and suggestion band (`KeyboardPreferences`, read once when the screen opens). The
  band is empty, as over an empty field. The previews take no touches.
- Each keyboard lies on its own rounded card in the background iOS draws for a keyboard over a plain app, `#E2E3E8`
  in light and `#202020` in dark (`KeyboardAppearance.plainBackdrop`, measured), on the app's plain grouped background
  (owner, 2026-12-29, in place of one background fading into the other: "the gradient isn't very nice").
- The carousel is given the share of its width a page takes, as Flutter's `PageView` is its
  `viewportFraction` (owner, 2026-12-31): 0.9, with 10 pt of it between the cards, so about 14 pt of the previous and
  of the next theme's cards show at the edges and say the pages can be swiped (owner, 2026-12-29: "Neighbours peek
  in"); a swipe that starts on those edges turns the page too. Where the height is what shrinks the keyboards (a
  short screen, large keys, the app's tab bar), the cards are narrower than that share and the pages stand as close
  as the cards are wide, so more of the neighbours shows: pages of the full share kept the cards centred in them
  and pushed the neighbours off the screen (iPhone 13 mini and SE, owner, 2026-12-31).
- Both keyboards are laid out as wide as the window and scaled down together until they fit the page's width and two
  fit its height with 12 pt above and below and at least 16 pt between.
- Under the pages: the theme's name and one button, «Select» for any theme but the chosen one and a disabled
  «Selected» for that. The theme's place among the twelve is not shown (owner, 2026-12-29). Selecting stores the theme at once; leaving the screen without selecting changes
  nothing.
- `bash tool/capture_picker.sh [simulator]` screenshots the screen on every theme's page
  (`-themePickerShows <theme>` opens the app on it).

## The language mark on the space bar (owner, measured 2026-12-26)

The owner: "To the bottom right of the keyboard, add a small Ա symbol, similar to how native iOS armenian keyboard has
it. Make it so that it respects the theme." iOS 27.2 draws it on the space bar itself, inside the keys, so Hayatar
draws it in the same place.

- **What iOS draws**: «Ա» in the space bar's lower right corner (iOS English draws a narrow «A» there). It is the
  system font at 13.5 pt, regular: SF Armenian has no narrow width, so its ink box is 7.67 × 10 pt with the tail
  below the baseline, and the stroke is 1.19 pt. Drawing «Ա» at 13.5 pt gives the same box and stroke to the pixel,
  and the narrow system font at 13.5 pt gives iOS English's «A», 5.33 × 9.67 pt. The ink ends 6.33 pt from the
  face's right edge and 5.33 pt above its bottom in portrait, whether the keys are iOS Armenian's 37.33 pt or iOS
  English's 43 pt (both baselines sit 6 pt above the bottom). In landscape it ends 5.67 and 5.67 pt in.
- **Colour**: black at 20 % over the key's face in light and white at 30 % in dark. That is `#CCCCCC` on a white key
  and `#7C7C7C` on `#444444`, within 1/255 over all 8 measured faces (plain and coloured apps, and a field asking
  for dark). Its contrast with the face is at least 1.60 in light and 2.09 in dark.
- **When**: on every captured state with a space bar. That is 183 captures: the letters and numbers pages, every
  keyboard type, shift and caps lock, light and dark. It is also there with iOS Armenian as the only keyboard
  (iOS then drops the globe row and labels the page key «.?123»). It goes when holding the space bar blanks the
  keys for moving the caret, and comes back with them. In screen recordings it reaches full colour 0.12 to 0.19 s
  after the keyboard settles, over 1 to 3 frames, and then stays until the keyboard goes (up to 26 s were
  recorded) without fading.
- **What Hayatar does**: `KeyboardLayout.languageMark` (`LanguageMark`: the text and the box its ink fills) sits in
  the space bar's corner, at iOS's insets for the orientation (`KeyMetrics.languageMarkRightInset`,
  `languageMarkBottomInset`), and its lower right corner lands on a whole pixel. It is there on every page, letter
  layout, key size and field, and nil in caret mode. It takes no touches: a tap on it goes to the space key, as
  before. The extension draws it as one layer above the keys (`LanguageMarkLayer`). `KeyArtwork` sizes the system
  font so that its ink is as tall as the box (13.5 pt) and finds the picture's pixels that are at least half inked,
  as iOS's were measured. Those pixels' lower right corner goes on the box's. Placing CoreText's image bounds there
  instead put the letter a pixel left of iOS's and cut off its faintest left column. The layer is redrawn only when
  the mark or its colour changes, never on a key press, and it fades with the keys in caret mode. Hayatar shows it
  from the keys' first frame; iOS's 0.15 s delay is not copied.
- **Theme**: the palette role `languageMark`. Default is iOS's colour above. A theme's pale letters on dark keys
  look like iOS's dark keyboard, so a theme's mark is its letters' tone at iOS's dark opacity, 30 %. Contrast is 2.02
  to 2.26 on the space bar against iOS's least of 1.60, and 1.63 to 1.82 on a held space bar against Default's 1.51.
  The held tone was tried first and read 1.84 to 1.91 at rest, but a held space bar takes that same tone, so the
  mark went for the whole of every tap.
- `tool/measure_language_mark.sh` writes `reference/keyboard/*/armenian/language-mark.tsv` from the input-state and
  backdrop captures: each capture's face, mark and box. The space bar it sits in comes from the same capture's key
  measurements. `LanguageMarkTests` and `KeyboardThemeTests` pin them.

## Emoji (owner, 2026-12-26)

An emoji key right before the space bar opens an emoji panel in place of the keys, with a search typed in Armenian on
Hayatar's own keys. The key is the setting `showEmojiKey` («Emoji key next to the space bar» under Layout), on by
default; switched off, the row is as before and the panel cannot be reached. A keyboard extension cannot open iOS's
own emoji keyboard, so the panel and the search are Hayatar's.

### Where the emoji and their words come from

- The list, its categories, its order and each emoji's version: Unicode's `emoji-test.txt` (17.0). Names and
  keywords in Armenian: CLDR's `annotations/hy.xml` and `annotationsDerived/hy.xml` (release 48). Both under the
  Unicode License v3. `tool/fetch_emoji_sources.sh` downloads them to `misc/emoji/` (not tracked);
  `tool/build_emoji_table.pl` turns them into `HayatarKeyboard/Emoji/emoji-hy.tsv` (1,914 emoji, 195 KB), which is
  checked in.
- iOS has no public call that lists emoji, and its own Armenian search words are in a private framework
  (`CoreEmoji.framework/…/hy.lproj`, about 1,770 words on macOS 27.2). They are Apple's and are neither read nor
  shipped; CLDR's words are fewer and worded differently, so the same query can find other emoji than on iOS.
- English names are not shipped: Hayatar's keys cannot type Latin letters.
- An emoji with skin tones is one cell; its tones are offered when it is held, and the tone chosen is written by the
  next tap. Of the emoji with two people only the forms where both have one tone are offered.
- The device's font decides what is shown: the newest Emoji version of which the font draws one emoji is found when
  the table is read, and later versions are left out. One table serves every iOS version.

### What iOS does (recorded 2026-12-26)

iOS's emoji keyboard, opened from iOS Armenian, was recorded on its own simulator «iPhone 18 Pro Emoji» by
`tool/capture_emoji_keyboard.sh` (enabling the emoji keyboard turns every globe key into an emoji key, so it stays
off the other simulators). Tables: `reference/keyboard/iphone-18-pro-ios27.2/armenian/emoji/`. Frames are the
screen tree's and exact; colours and drawn sizes are read off screenshots, to a third of a point.

- The panel is taller than the letters (388 pt of keyboard frame against 306): a 53 pt band with the search field
  (384 × 40 at 9, 10; corners of about 13 pt), a 30 pt section title, five rows of 32 pt keys every 46 × 38.67 pt
  that scroll sideways and fill column by column, 14 pt more between sections, and a bar of nine section icons and
  delete. Round faces are drawn 29.33 pt across. The key for the letters is under the keyboard, where iOS keeps the
  globe. Every change between letters, panel and search is a cut, with no animation.
- The emoji used lately are 30, newest first. The panel opens where it was left.
- Search: the band grows to 97 pt (the field, then a strip of found emoji 41 pt tall, one every 53 pt, drawn 38 pt)
  over the ordinary letters, whose return key becomes a blue Done. The query's last word has to begin a word of the
  emoji and every word before it has to be one; capitals do not matter; a fragment from inside a word finds nothing.
  A tap on a found emoji writes it and the search stays as it is. Done goes back to the letters and forgets the
  query; the emoji key goes back to the panel, whose field keeps the query. Nothing typed shows the emoji used
  lately; nothing found shows a notice. The search's field is a text field of iOS inside the
  keyboard (it takes the focus there while the document keeps the keyboard's text proxy): its caret, its clear
  button, selecting by touch and the edit menu's cut, copy, paste and select are iOS's own, and the keys type on
  from whatever the field was left as (owner, 2026-12-27).
- iOS orders what it finds by the matched word in alphabetical order, then by weights of its own. Its words spell
  «եւ» and the «և» its own key types finds nothing («արև» nothing, «արեւ» 12).
- Holding an emoji with skin tones opens a bar of the plain form and five tones 44 pt apart, 16.67 pt above the key;
  it stays when the finger lifts, a tap on a tone writes it, a tap elsewhere closes it, and the tone is remembered
  for that emoji. Holding an emoji without tones writes nothing.
- A held delete repeats after 0.45 s, every 0.1 s, and by words after 21 emoji.
- iOS 27.2 has no Armenian for the panel's texts: titles, «Search Emoji» and «No Results» show in the system's
  language.

### What Hayatar does

- Bottom row with the key: page switch 1.5 · comma 1 · emoji 1 · space the rest (3 of 10 in portrait) · colon 1 ·
  return; in an email field the emoji key comes right before the space bar as well. The key acts when it is let go,
  and only if the finger went down on it.
- The panel has iOS's sizes and colours (`EmojiPanelView.Metrics`, the `emoji…` roles of `KeyboardPalette`, pinned
  to the tables by `EmojiPanelColourTests`) and is 330 pt tall in portrait, so the keyboard grows as iOS's does; lying
  down it keeps the keys' height and shows the rows that fit. Like the suggestions it lies on iOS's backdrop, so a
  theme does not colour it.
- Every section has its title over its first key, 2 pt right of it, as iOS has; the title of the section under the
  panel's left edge stays at 16 pt until the section's end pushes it out, and a section's icon brings its first key
  to 14 pt. A finger sliding along the icons brings each section it comes over, as iOS does (owner,
  2026-12-27; not recorded on iOS). A title wider than its section's keys (a few
  emoji used lately; iOS starts with thirty) is cut short with «…» where the keys end (owner, 2026-12-27).
- A tap writes the emoji and the panel stays. The 30 written last are kept on the device by the keyboard alone, in
  the order written; they are not synced and need no full access. The panel opens where it was left. Holding
  anywhere among them, an emoji or between, offers «Մաքրել» in a bubble that stays; a tap on it forgets them all
  and keeps the skin tones chosen, a tap elsewhere closes it. An emoji held there that has skin tones offers them above it as
  anywhere, with «Մաքրել» below it (owner, 2026-12-27).
- Search as iOS: the same band, the same matching rule, Done, the kept query, the emoji used lately while nothing
  is typed. Every typing rule works on the query as on a field (delete and its repeat, caret mode on the space bar,
  shift), except that the query starts without a capital and a slide over the letters writes no word. The field's
  caps lock is kept across a search.
- The skin tones as iOS: the bar stays, a tap or the lifting finger chooses, the tone is remembered.

Differences from iOS, all intended or forced:

- **The texts are Armenian** («Փնտրել», «Արդյունք չկա», «Մաքրել», the section titles in capitals). They are
  Hayatar's own wording; iOS has none to match.
- **«ԱԲԳ» leads the bar**, since an extension cannot draw under the keyboard; the nine sections share what is left,
  32.9 pt each against iOS's 37. The icons are the nearest SF Symbols iOS 15 has, where iOS draws its own.
- **What a query finds.** CLDR's words find more than iOS's (the same rule gives «սիր» 51 emoji against iOS's 13,
  «դրոշ» 276 against 9: every flag has the word; `search-vs-cldr.tsv`) and three of iOS's results are missed. With
  no weights to order by, a name comes before a keyword, a whole word before the start of one, and equals stay in
  the panel's order; at most 100 are shown. «և» finds «եւ».
- **Order inside a section** is Unicode's; iOS has its own, which was recorded only for what one screen shows.
- **A found emoji is drawn 32 pt**, not 38: above 32 pt the font costs 2.8 times the memory (below).
- **Delete repeats as Hayatar's delete key does** (0.5 s, then 0.1 s, words after 20), one rule for both.
- Not built: the clear button in the search field, the tip iOS shows at the first hold, the growing of a pressed
  emoji, iOS's snapping of a scroll to whole columns, the couples' two-tone forms, Smileys after the recent ones
  in an empty search.

### What it costs (measured on the simulator, debug build, 2026-12-26)

- Nothing is read until the panel is first opened. Then, off the main thread: the table in 21 ms and the search's
  index in 35 ms. A search runs at each key of the query: 0.25 ms on average, 0.8 ms for the slowest one-letter
  query (`CostTests`).
- Memory, by `tool/measure_emoji_memory.sh` (the extension's footprint): 14 MB with the keys alone, 30 MB with the
  panel open, 36 MB after swiping through every emoji.
- Getting there took three measured changes. A font keeps a decoded picture of every emoji it has drawn (about 47 KB
  at 32 pt) for as long as it lives, and the system's emoji font lives as long as the keyboard: drawn with labels, a
  look through every emoji left the extension at 121 MB, and neither closing the panel nor a memory warning gave it
  back. So (1) emoji are drawn at 32 pt at most, where the font uses its 96-pixel pictures; above that it scales
  down from 160-pixel ones at 2.8 times the memory; (2) the panel draws with a font of its own, read from the
  system font's file, and replaces it every 150 emoji (`EmojiPainter`); (3) a closed panel is discarded, cells and
  all, and built anew when opened.
- Not measured: a phone. Whether a keyboard extension may read the font's file there decides whether (2) holds; if
  it may not, the painter falls back to the system's font and memory grows with the emoji seen, as before. What
  replacing the font costs in a scroll's smoothness was not measured either.

## Staying the keyboard iOS shows (2026-12-28)

The owner saw iOS's own keyboard open in place of Hayatar on a phone where Hayatar was the only keyboard switched
on. Everything below was measured on the simulator «Stress Phone» (iPhone 18 Pro, iOS 27.2, Hayatar alone in the
keyboard list); the scripts and screenshots of the experiments are under `misc/robustness/`. Nothing here was
measured on a phone: the simulator sets no memory limit and may time a start differently.

- **iOS shows its own Armenian keyboard whenever the extension's process ends or starts too slowly**, and keeps it
  for that field; the next field gets Hayatar back. Ending the process while the keyboard shows, while it is hidden
  and as a field takes focus all did it. A start whose main thread was held 4 s still showed Hayatar; held 5 s, iOS
  gave up and showed its own keyboard although the extension was alive and finished starting behind it. A main
  thread held 25 s on a key press was left alone by the simulator.
- **A closed keyboard's views stayed in memory**: iOS makes a new view controller at every opening and keeps the
  process, and UIKit keeps each closed controller's root view with whatever is still in it. Hayatar left its key
  views and their pictures there: 1.5 MB an opening (17 MB to 38 MB in 15 openings). Developers report iPhones
  ending a keyboard extension at about 77 MB (60 to 77 MB by model, no figure from Apple), without a crash report:
  some 40 openings. This is the likeliest cause of what the owner saw. Now the controller takes its views out of
  the root when the keyboard closes, and what is costly to read or draw (the dictionary, the letter odds, the key
  pictures) is held once per process by `KeyboardResources`. Left behind per opening: 13 to 35 KB over runs of 150 and 300 openings, all
  UIKit's own objects. `tool/measure_open_close_memory.sh` measures it and fails past 100 KB or when a key view of
  a closed keyboard is still alive.
- **An opening after the first draws its keys in 3 to 4 ms** from `viewWillAppear` (21 to 24 ms before), and the
  dictionary is there at once: a new controller no longer reads it again. The settings in iCloud are asked for on
  a queue of their own; they used to hold the dictionary back a third of a second at every opening.
- **Which fields iOS keeps for its own keyboard when Hayatar is the only one switched on** (all 92 input states):
  phone pads (`.phonePad`, `.namePhonePad`, content type telephone number), secure fields, and the content types
  username and credit card number (the sign-in email field of the catalog, a username field, as well). There iOS
  shows its English keyboard or its pads; nothing an extension does changes that. Every other state shows Hayatar,
  the ASCII-only field and the number pads included: iOS takes those away only while a keyboard of its own is
  switched on (the note under "States iOS takes over" was recorded with iOS English switched on). A digit pad
  therefore opens Hayatar on its numbers page.
- **What tells the causes apart on a phone**: iOS's *Armenian* keyboard in an ordinary field means the extension
  ended or started too slowly; iOS's *English* keyboard or a pad means the field asked for it. A keyboard ended
  for memory leaves a `JetsamEvent` report naming `HayatarKeyboard` under Settings › Privacy & Security ›
  Analytics & Improvements › Analytics Data; a crash leaves a `HayatarKeyboard` report there.
- Typing itself was never slow in these runs: 0.4 ms for a key in the middle, 2.6 ms at the 95th percentile.
  Memory warnings, twelve changes of appearance, the emoji panel and the app ended seven times under the keyboard
  left the same process running and typing.
- The comma and colon keys' texts are typed freely in the app and each character becomes a picture: the core cuts
  a key's text at 4 characters and its held alternatives at 16.
- Reading a slide has a fixed amount of work and keeps only the words asked for (32 at most): a finger wandering
  over every key took 99 ms and 1.5 MB and takes 38 ms and 0.2 MB; a layout with every key at one spot took 8.7 s and
  39.5 MB and takes 24 ms. The words read are the same for all 40,000 readings of the quality corpus
  (`fastspell/tests/swipe_stress.cpp`, run by `fastspell/tests/run.sh`).
- Left as they are: a caret drag past the end of the text the host reports may land inside an emoji; a host that
  changes the return key while text is typed starts a new typing session. Neither was reproduced.
- **The keyboard keeps a health record** (`KeyboardHealth`, written by `KeyboardHealthLog` at each opening and
  closing): how often it started and opened, how many of its processes ended while their keyboard showed, the
  slowest start, the most memory used and the least iOS had left for it. With full access the app's About screen
  shows it, so a phone can tell an ended keyboard from a slow start. Checked on the simulator: ending the process
  under a showing keyboard is counted by the next process; an app ended under its keyboard is not.
- **Nothing of Hayatar's stays behind an opening any more, and what iOS itself leaves cannot add up** (owner,
  2026-12-28: "ideally, no memory should just be added"). (1) The controller's root is a plain view, set in
  `loadView`: UIKit never freed the `UIInputView` it makes otherwise, nor its layout engine (167 of them after 167
  openings, none now). The keyboard over a message field differs from before in under 0.2 % of the screenshot's
  bytes, light and dark. Left behind per opening now: 2 KB over 150 openings, 11 KB over 300, all of it iOS's own
  objects for the opening's session (`_UIViewServiceLegacyClientSession`, `_UITextDocumentInterface`, its queues):
  no class of Hayatar's grows. (2) `KeyboardProcessRenewal`: a keyboard that closes after its 500th opening, or
  with under 16 MB left before iOS's limit (`os_proc_available_memory`), ends its own process. With the process
  ended at *every* close, 60 of 60 openings still showed Hayatar, 0.8 s and 0.4 s apart; with the limit at 20
  openings, 60 openings ran in three processes, all Hayatar. Not at every close: a start right after an ending
  took up to 2.8 s in those runs, too near the 4 to 5 s at which iOS gives up.

## The iOS Armenian layout (owner, 2026-12-28)

The owner: "Make a layout option that is exactly like the native iOS Armenian. Do measurements on various devices and
ensure that it is indeed exactly like it. This keyboard has extra things, so this should still be included." Then:
"also do iPad".

A fifth letter layout, «iOS Armenian» (`LetterLayout.iosArmenian`, stored as `iosArmenian`). With compact keys it draws
every letter, shift and delete where iOS Armenian 27.2 draws them; with standard keys it keeps the arrangement at
Hayatar's taller size.

- **Measured**: iOS Armenian's letters page on eight phones, one per screen width iOS 27.2 runs on (375 pt twice:
  iPhone 13 mini and iPhone SE 3; 390, 393, 402, 414, 420, 430, 440), and on six iPads, each upright and on its side,
  by `tool/measure_ios_armenian_on_devices.sh`. Tables: `reference/keyboard/<simulator>[-landscape]-ios27.2/`, with
  the screen's size and pixels per point in `screen.tsv`. `IOSArmenianLayoutTests` places the layout on every one of
  them and compares each key above the bottom row to the pixel (to 2 pixels on the iPhone 13 mini, whose screenshot
  is scaled down from the 3 pixels a point iOS draws at).
- **Letters**: «էթփձջևրչճժշ», «քոեռտըւիօպխ», «ասդֆգհյկլծ», «զղցվբնմ»: «և» has a key of its own, and «խ», «ծ», «շ»
  sit where iOS has them, not where the phonetic layout does.
- **A phone's rows share one grid of eleven columns** (`LetterGrid`): the third row's ten keys are centred on it, half
  a key off the rows around it, and the fourth row's seven letters stand on columns 3 to 9. Shift and delete are 1.4
  columns wide at the row's ends. The other layouts cut each row by its own keys, as before.
- **Compact keys are iOS Armenian's on every phone, no longer the iPhone 18 Pro's on all** (`KeyMetrics.phoneCompact`).
  iOS cuts the height it gives four rows of English into five: 216 pt on phones up to 402 pt wide, 224 pt from 414 pt,
  225 pt on the iPhone 13 mini; on its side 160 pt, 167 pt on the mini. A row holds a key and 6 pt upright (5 pt on
  its side), so rows are 43.2 pt and keys 37.2 pt on most phones, and each key's top and bottom go to whole pixels
  separately: rows alternate between 37.33 and 37 pt, as iOS's do. On its side keys are 5 pt apart and rows start 3 pt
  from where the keys' room starts (upright 6 pt and 3.5 pt). This holds for every letter layout with compact keys.
- **On its side iOS keeps room beside the rows that no call reports**: 75.5 pt from the screen's edge, 117.5 pt on
  phones 414 pt wide or more, 68.5 pt on a phone with a home button. It gives a keyboard extension a view centred on
  the screen and a little wider than those rows (694 pt against 693 on an iPhone 17e, safe area 0), so `KeySpacing`
  starts a phone's compact rows by the screen, half a point inside the view there. Found by comparing screenshots:
  Hayatar's keys were 2.7 pt off and narrower before it. The classes of phone are one enum, `PhoneClass`.
- **A half pixel goes up** (`snappedToPixels`): sums that should end on a half pixel end a hair under it for some
  widths (430, 440 pt), and iOS's keys show the half went up.
- **Glyph sizes are a metric** (`GlyphSizes`), where the key's height used to set them. iOS Armenian's are the same on
  every phone whatever the key's height: a capital 16 pt tall and shift 20 pt wide upright (letters 21.7 pt, symbols
  19 pt, «123» 17.3 pt), 12 pt and 19 pt on its side (16, 17.7 and 15 pt). Hayatar's compact keys drew capitals
  14.7 pt tall. Standard keys keep their sizes. Across an iPad iOS's are the phone's upright and larger on its side
  (a capital 19.5 pt tall: letters 26.5 pt). After the change Hayatar's capitals measure 16 pt and its shift
  20 × 17.7 pt against iOS's 20 × 17.3 on an iPhone 17e; its letters are up to 0.7 pt narrower than iOS's.
- **Across an iPad up to 11 inches the arrangement is iOS's own for an iPad** (`KeyboardForm.pad`, a keyboard at
  least 500 pt wide on an iPad; the keyboard an iPad floats, `.floating`, is an upright phone's however the iPad is
  held): delete ends the first row and return the
  third, shift stands at both ends of the fourth beside two punctuation keys, and each row starts a quarter key
  further in. Widths are columns of the first row's 12.25: delete 1.25, return 1.75, each shift 1.625. Spacing differs
  by iPad and is a table by keyboard width (`KeyMetrics.padCompact`: rows 51 to 51.6 pt upright, 67.4 to 68.6 pt on
  its side; the nearest measured width serves a width never measured, such as a split view's).
- **What stays Hayatar's** ("extra things"): the bottom row (page key, globe, comma, emoji, space, colon, return, in
  Hayatar's widths), hints and held alternatives (1 to 5 on «է» to «ջ», 6 to 0 on «ր» to «շ»; «և» has none), the «ու»
  key setting, the language mark, the suggestion bar, slide typing. On an iPad iOS's two punctuation keys in the
  fourth row are Hayatar's comma and colon keys (without a colon key the right shift takes its room), and the bottom
  row is emoji, «123», globe, space, «123».
- **Not followed**: iOS's numbers page (its own characters in three rows of ten, nine and nine, no symbols page);
  Hayatar's two pages stay, in rows of ten. On an iPad iOS's dictation and hide-keyboard keys have no counterpart, and the
  number pages still hold delete and return where a phone has them.
- **13-inch iPads are not done.** iOS shows another arrangement there (measured, `ipad-air-13-inch-m4`,
  `ipad-pro-13-inch-m5`): seven more punctuation keys, tab, a key that switches to Latin letters, and a return key two
  rows tall with a step in it, which Hayatar's rectangular keys cannot draw. Until then a 13-inch iPad gets the
  11-inch arrangement at the widest measured spacing.
- **On the device** `tool/compare_with_ios_armenian.sh` screenshots Hayatar with this layout and compact keys,
  measures every key from the pixels and lists the distance to iOS's key of the same place. Run on 2026-12-28 and 29:
  0.00 pt on every key above the bottom row, upright and on its side, on iPhone 13 mini, SE 3, 17e, 16, 11, Air,
  16 Plus and 18 Pro Max and on iPad mini, Air 11-inch and Pro 11-inch (the iPhone 18 Pro was in use by another
  session and has only the core's test). Where the keyboard stands on the screen is not compared: Hayatar's band
  above the keys and iOS's 18 pt strip put its keys up to 9 pt higher on a phone upright with a medium bar, 2 pt on
  its side, and 3.5 to 5 pt lower on an iPad.

## The layout screen (owner, 2026-12-29)

The owner: "For the theme, there is a new screen for picking which colors to use, which has a very nice preview of
keyboard with swiping to see what is on it. Use something similar for layout as well as for all other options which
change the layout, such as the U letter."

- **One screen, «Layout and keys» in the settings.** On top the user's own keyboard in a letter layout, swiped
  through sideways as the themes are, round and round, with the name of the layout shown and a button that selects it.
  It is drawn once, in the system's appearance and the chosen theme, where a theme's page draws it in light and in dark.
- **Under it the settings that change what the keys are**: the «ու» key, hints, the emoji key, key size, the comma
  and colon keys' characters and their held characters. Each change is stored and redraws the keyboards above at
  once, on the page that was showing. They left the settings' form, which had them without a keyboard to look at.
- **Left where they were**: the suggestion bar's height and whether suggestions show (Appearance and Suggestions in
  the form). `displayColon`, which takes the colon key away, still has no control anywhere.
- **One carousel for both screens** (`PageCarouselView`, which shows the pages of a `PageWindow` on a `PageRing`),
  one page view (`KeyboardPreviewPageView`, a card per appearance asked for) and one bar with the name and the
  button (`ChoiceSelectionBar`). Four layouts are fewer than the five pages the carousel holds, so a layout can stand
  at both of its ends: the window follows the page in the middle by its slot, whatever page it shows.
- **The settings are read when the screen opens and after each change on it**: SwiftUI builds the screen long before,
  and a copy taken then showed the keyboard as it was before the last visit.
- **A reformed dictionary reads the «և» key's capitals as «և»** (`Orthography.writingYev`): «Եւ» at a word's start
  and «ԵՒ» anywhere, which the key types at a sentence's start and under caps lock since «և» has them. Without it
  a sentence's first «Եւ» would be looked up as «եւ», which a reformed dictionary does not hold.
- `PICKER=layout bash tool/capture_picker.sh [simulator]` screenshots the screen on every layout's page
  (`-layoutPickerShows <layout>`). Seen on an iPhone 17e, 2026-12-29: every layout's page; hints going from the
  keyboard and «ու» coming onto it as their switches are tapped; swipes on through all four layouts and back.

