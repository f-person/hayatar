# Hayatar

Armenian keyboard for iOS: the app (`hayatar/`), the keyboard extension (`HayatarKeyboard/`), the keyboard's
logic as a Swift package (`HayatarKeyboardCore/`), settings shared by both (`SharedDefaults/`) and the
dictionary engine (`fastspell/`). Behaviour decisions and measurements are in `docs/rewrite-requirements.md`.

# Conventions

- test runner: `bash tool/test_keyboard_core.sh [swift test arguments]` runs the core's tests on the macOS
  builder (the guest has no Swift); `bash tool/test_shared_defaults.sh [swift test arguments]` for the shared
  settings (`SharedDefaults/Tests/`); `bash fastspell/tests/run.sh` for the dictionary engine.
- hot path: a key press to its drawn response (`KeyboardView`, `TypingSession`, `KeyboardLayout`,
  `TapAttribution`) and a swipe's path to its words (`fastspell/src/swipe.cpp`).
- themes: everything the keyboard draws takes its colour from a `KeyboardPalette` role, never a literal or a
  system colour. An addition uses an existing role or adds one with a value for every `KeyboardTheme` and
  appearance, and `KeyboardThemeTests` pins its contrast (owner, 2026-12-26).
- changelog: none; commit messages carry the kind (`feat(keyboard): …`).
- sealed-variant delimiter: default.

# Agent setup

- Runner: as above. Parallel agents may share it; each `swift test` run takes the package's build lock, so
  runs queue rather than collide.
- App and extension builds: the `xcode` MCP server (`BuildProject`), project `hayatar.xcodeproj`.
- Device runs and captures: `tool/capture_input_states.sh`, `tool/capture_key_presses.sh` (simulator, on the builder);
  `tool/capture_picker.sh` screenshots the app's theme screen on every theme's page, and with `PICKER=layout` its
  layout screen on every layout's;
  `tool/capture_emoji_keyboard.sh` records iOS's emoji keyboard on its own simulator «iPhone 18 Pro Emoji» (enabling
  the emoji keyboard turns every globe key into an emoji key, so it stays off the other simulators).
- iOS Armenian's own layout: `tool/measure_ios_armenian_on_devices.sh` measures iOS's keys on every phone width and
  iPad (it prepares a new simulator's keyboard list and turns an iPad with `tool/turn_simulator.py`);
  `tool/compare_with_ios_armenian.sh` screenshots Hayatar's «iOS Armenian» layout there and lists each key's distance
  from iOS's. A simulator is addressed by identifier in Xcode's tools and shut down when a script is done with it:
  the builder shuts down any left idle for 20 minutes.
- Two fingers: `tool/measure_caret_selection.sh` records what a second finger does while the first holds the space bar
  (`tool/caret_selection/experiments.tsv`), through `tool/touch_injector`, which gives each finger its own timeline.
  Xcode's interaction tools (`mt`) put every finger down at the gesture's start, and take a simulator's identifier, not
  a name that other simulators' names begin with.
- Emoji: `tool/fetch_emoji_sources.sh` then `perl tool/build_emoji_table.pl` rebuild the shipped table;
  `tool/capture_hayatar_emoji.sh` screenshots the panel and the search, `tool/measure_emoji_memory.sh` measures the
  extension's memory through a look at every emoji. The panel draws emoji through `EmojiPainter` only: a label or
  any other drawing with the system's emoji font keeps every emoji drawn in memory for good.
- Memory across openings: `tool/measure_open_close_memory.sh` opens and closes the keyboard 150 times and fails when an
  opening leaves more than 100 KB behind or a closed keyboard's key view stays alive. iOS makes a new view controller at
  every opening and keeps the process: what is costly lives in `KeyboardResources`, a controller takes its views out
  of its root view (a plain `UIView`: UIKit never frees a `UIInputView`) when it closes, and `KeyboardProcessRenewal`
  ends a closed keyboard's process after 500 openings or when memory runs short. The simulator «Stress Phone» has Hayatar as its only keyboard.
- Voice: the microphone key at the end of the suggestion band listens and recognises through a hidden web page
  (`VoiceCapture`, `VoicePage`): iOS gives a keyboard no microphone, a page it hosts may ask for one, and the page runs
  tinyasr (WebAssembly) with the Armenian model in WebKit's own process. Neither is in git: the keyboard's build fetches
  the engine (`tool/fetch_voice_engine.sh`, pinned by commit and checksum, kept in `HayatarKeyboard/Voice/`) and bundles it;
  the app downloads the model (`VoiceDownload`) into the shared container, pinned by checksum in `SharedDefaults/VoiceFiles.swift`.
  The page is loaded when the keyboard opens and the engine at the first dictation, on a thread of its own with one helper;
  words are written into the field as they are heard and corrected in place (`DictationWriter` in the core).
  `tool/check_voice_capture.sh` puts the model there from the checkouts beside this project (`../tinyasr-runtime`, `../TinyASR`),
  taps the key on a simulator and prints what was heard, every change of the field and the memory of the extension and of
  WebKit's processes; `REPEAT`, `PACE=speech` and `THREADS` make it a long dictation for stress and speed. The builder has no
  audio device and WebKit moves no sound without one, so the page hears a recording there; the microphone itself and the
  page's memory limit are checked on a phone. The script's tap reads the screen, which holds every script to the page back
  about 1.3 s: time from tap to listening is only true when listening starts from inside the keyboard.
- The app compiles five of the extension's files for its theme screen: `KeyboardView`, `KeyArtwork`, `SwipeTrail`,
  `SuggestionBarView` and `KeyboardSettingsReader`. They may use each other, the core and `SharedDefaults` only; what
  needs anything else of the extension (as `resourceNeeds` does) lives in another file.
- Subagent model: Opus.
- HTML for the owner and anything an agent must keep goes under `misc/<task>/` (gitignored).
- Never commit or stage; the working tree holds the owner's in-progress edits (`git status` at session start).
