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
