# Voice files

Speech recognition by [tinyasr](https://github.com/dkaraush/tinyasr) (Apache 2.0, `LICENSE-tinyasr`), kept in Git LFS.
The models were trained primarily on YODAS v3 (CC BY 3.0); the speech detector is Silero VAD (MIT).

| File | Source | Version | SHA-256 |
|---|---|---|---|
| `engine/tinyasr.wasm` | `github.com/dkaraush/tinyasr`, `web/` | commit `c2e03f2` (2026-12-29) | `feaf674f…2eb0e7` |
| `engine/tinyasr-mt.wasm` | same | same | `80207fee…91676e` |
| `model/ka-hy.tzf.gz` | `huggingface.co/TelegramMessenger/TinyASR`, `models/` | revision `0b8ad96` (2026-12-29) | `28977ea8…e5d73b` |
| `model/silero_vad.onnx.gz` | same | same | `4f4fd094…7fbc13` |

The keyboard's build bundles `engine/` (`tool/bundle_voice_engine.sh` holds the full checksums). `model/` is the copy
the simulator check uses; the app does not ship it and downloads the same two files from Hugging Face, pinned by
revision and checksum in `SharedDefaults/VoiceFiles.swift`. A new version changes the files here and both pins.
