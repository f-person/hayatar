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
- changelog: none; commit messages carry the kind (`feat(keyboard): …`).
- sealed-variant delimiter: default.

# Agent setup

- Runner: as above. Parallel agents may share it; each `swift test` run takes the package's build lock, so
  runs queue rather than collide.
- App and extension builds: the `xcode` MCP server (`BuildProject`), project `hayatar.xcodeproj`.
- Device runs and captures: `tool/capture_input_states.sh`, `tool/capture_key_presses.sh` (simulator, on the builder).
- Subagent model: Opus.
- HTML for the owner and anything an agent must keep goes under `misc/<task>/` (gitignored).
- Never commit or stage; the working tree holds the owner's in-progress edits (`git status` at session start).
