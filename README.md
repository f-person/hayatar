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

* [KeyboardKit](https://github.com/KeyboardKit/KeyboardKit), the package that makes
  this project a lot easier to build
* [ArmenianKeyboard](https://github.com/deimusmeister/ArmenianKeyboard) for existing :)
* [Hunspell-iOS](https://github.com/aaronSig/Hunspell-iOS), the iOS port of Hunspell
  that powers the word suggestions/spell checking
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
