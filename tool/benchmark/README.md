# Keyboard benchmarks

Four benchmarks that type Armenian text the way the keyboard is used. All run on a Mac with Xcode;
from the VM prefix the command with `ssh builder`.

| Benchmark | What runs | Command | Results |
|---|---|---|---|
| In-process | The keyboard's real code (controller, KeyboardKit, the SwiftUI view, Hunspell, the dictionaries) hosted inside a small app in the iOS Simulator. The app shows the keyboard, re-shows it, then types a text through the keyboard's own action handler at a fixed pace and can take words from the suggestion bar. Measures set-up time, key handling time, time until the bar updates, long frames, memory and CPU, and checks the typed text. | `bash tool/benchmark/inprocess/run.sh` (one run), `bash tool/benchmark/inprocess/run_matrix.sh` (all configurations, about 25 minutes) | `results/inprocess/<run>/summary.txt`, `inprocess/table.sh` for one table |
| Native replay | Only the vendored Hunspell code, fed the lookup text the app would send for every keystroke of a text, with and without picking. No simulator. About a minute. | `bash tool/benchmark/native/run.sh` | `results/native/`, tables printed by `native/summarise.sh` |
| Real extension, launch and hide/show | The installed keyboard extension itself. A host app asks iOS for the Armenian keyboard and shows and hides it. Measures launch time, memory per show and leaks. `VARIANT=noemoji` compares against a build without KeyboardKit's hidden emoji keyboard. | `bash tool/benchmark/ui/lifecycle.sh` | `results/lifecycle/<run>/` |
| Real keyboard (UI test) | An optimised build of the app; a UI test taps the real keys of the keyboard extension while a script records the extension's memory, CPU and log. | `bash tool/benchmark/ui/run.sh` | `results/ui/<run>/summary.txt` |

Settings of each run (dictionary, layout, pace, suggestions on or off, Debug or Release) are environment
variables listed at the top of each `run.sh`. Texts to type live in `texts/`.

## Finding a cause

- `inprocess/variant.sh <name>` runs the typing benchmark on a patched copy with one suspect removed; the names are listed in the script. Compare with its `baseline`.
- `MEMORY_PROBE=1 bash inprocess/run.sh` saves `footprint`, `vmmap`, `heap` and `leaks` output before and after typing.
- `native/ngram_cost.sh` compares lookup time and correction quality with and without Hunspell's whole-dictionary scan.
- `sample_breakdown.pl <sample output>` shows how main-thread time splits between components.

## What each one can and cannot tell you

- **In-process** runs the same code as the extension but inside an app process: memory includes about
  15 MB of the host app, key presses are handed to the action handler instead of being synthesised as
  touches, and the text goes through KeyboardKit's `TextInputProxy` instead of the system's proxy.
- **Native replay** models the app's lookup rules in C++; it is for comparing dictionaries and finding
  hot functions quickly, and for the unoptimised versus optimised difference.
- **Real keyboard** is the only one that exercises the extension process and real touches. On the VM
  builder it could not run: `xcodebuild test` fails with "The test runner hung before establishing
  connection". It compiles and is untested beyond that.

The simulator has no iOS memory limit and a different CPU from a phone. Use the numbers to compare
configurations and to find the heavy parts; confirm absolute limits on a device.
