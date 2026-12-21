# Requirements for the rewritten keyboard

The rewrite replaces KeyboardKit and Hunspell with Hayatar's own code. These are the owner's decisions
so far. They apply to the new keyboard only; the KeyboardKit keyboard is not improved further.

## Rule

The new keyboard matches the iOS Armenian keyboard on the same device in layout, look and typing
behaviour, except for the differences listed under "Intended differences". The iOS side is recorded,
never written from memory: screenshots by `tool/capture_input_states.sh`, behaviour by
`tool/record_keyboard_scenarios.sh` into `reference/keyboard/`.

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

- The KeyboardKit keyboard's drawn-keys file places every key 18 pt above where it is drawn on screen: the
  extension's own coordinates start below the top of the keyboard frame iOS reports to the app. Scripted taps
  still land inside the keys, near their top edge. The new keyboard must report positions that are checked
  against a screenshot.
