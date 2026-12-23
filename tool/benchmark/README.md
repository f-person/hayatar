# Keyboard benchmarks

Benchmarks of the keyboard extension in the iOS Simulator. All run on a Mac with Xcode; the first is started
from the VM, the others are prefixed with `ssh builder`.

| Benchmark | What runs | Command | Results |
|---|---|---|---|
| Typed by script | The installed keyboard extension typing 103 keys by scripted touches, with suggestions on and off. Reads the extension process's CPU time and memory footprint. Optimised build. About 4 minutes. | `bash tool/benchmark/extension/run.sh` | `results/extension/<time>.tsv` |
| Launch and hide/show | The installed keyboard extension itself. A host app asks iOS for the Armenian keyboard and shows and hides it. Measures launch time, memory per show and leaks. | `bash tool/benchmark/ui/lifecycle.sh` | `results/lifecycle/<run>/` |
| UI test | An optimised build of the app; a UI test taps the real keys of the keyboard extension while a script records the extension's memory, CPU and log. On the VM builder it cannot run: `xcodebuild test` fails with "The test runner hung before establishing connection". | `bash tool/benchmark/ui/run.sh` | `results/ui/<run>/summary.txt` |

Settings of each run are environment variables listed at the top of each script. Texts to type live in `texts/`.

The simulator has no iOS memory limit and a different CPU from a phone. Use the numbers to compare versions and to
find the heavy parts; confirm absolute limits on a device.

The benchmarks of the earlier keyboard built on KeyboardKit and Hunspell (its code hosted in an app, and a replay
of Hunspell alone) were removed with it on 2026-12-24; their results are the comparison below.

## Typed by script: the last comparison with the KeyboardKit keyboard (2026-12-23, iPhone 18 Pro simulator, iOS 27.2, optimised build)

| Keyboard | Suggestions | CPU per key | Memory at first show | Memory after 103 keys |
|---|---|---|---|---|
| Hayatar (KeyboardKit, Hunspell) | on | 41.1 ms | 43 MB | 54 MB |
| Hayatar (KeyboardKit, Hunspell) | off | 24.1 ms | 39 MB | 48 MB |
| Hayatar (new, fastspell) | on | 9.8 ms | 13 MB | 23 MB |
| Hayatar (new, fastspell) | off | 5.8 ms | 13 MB | 23 MB |

One run per row. Both keyboards grow by about 10 MB during the run, the same with suggestions off, which points at
the script reading the extension's screen rather than at typing; on a device that reading does not happen. The
figures include the simulator-only file of drawn keys both keyboards write for the script.
