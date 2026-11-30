# CLAUDE.md

Personal macOS menu-bar transcription app. Product decisions and platform notes live in
[docs/design.md](docs/design.md); read it before changing behavior.

## Layout

- `Sources/TranscriptionCore/`: pure, unit-tested logic (no AppKit/Speech):
  - `Transcript.swift`: file format, naming, `TranscriptStore` (save/load)
  - `HotkeyStateMachine.swift`: Fn / Fn+Shift / Escape semantics
  - `Logic.swift`: search and snippets, live-text accumulation, focus classification, insertion policy
  - `SmartDate.swift`: relative date labels for the search window
- `Sources/SimpleTranscription/`: the app (AppKit + SwiftUI, Swift 5 language mode):
  - `AppDelegate.swift`: menu bar, permissions, login item, session orchestration
  - `HotkeyMonitor.swift`: CGEventTap that feeds `HotkeyStateMachine`
  - `SpeechEngine.swift`: SpeechAnalyzer/SpeechTranscriber setup, per-session analyzer, mic capture
  - `TextInserter.swift`: Accessibility focus inspection, paste via synthetic Cmd+V, clipboard restore
  - `Overlays.swift`: live transcript panel, toggle indicator, toast
  - `SearchWindow.swift`: transcript browser/search window
  - `main.swift`: app entry, plus `--transcribe-file <audio>` diagnostic mode
- `Resources/Info.plist`: bundle metadata (LSUIElement, usage strings)
- `scripts/build-app.sh`, `scripts/install.sh`: bundle, sign, install to `~/Applications`

## Commands

SwiftPM must run with `--disable-sandbox` (nested sandbox-exec is not permitted in the dev sandbox).

```sh
swift test --disable-sandbox
swift build --disable-sandbox
.build/debug/SimpleTranscription --transcribe-file tmp/x.aiff   # end-to-end speech check, no mic needed
say -o tmp/x.aiff "some words"                                 # make test audio
./scripts/build-app.sh        # signed .app in build/
./scripts/install.sh          # build + install + relaunch (outside the dev sandbox)
```

## Conventions

- TDD: put decision logic in `TranscriptionCore` with tests; keep the app layer thin.
- Branch: work directly on `main` (personal project).
- Temp files go in `./tmp` (gitignored).
- Keep it bare-bones: the hotkey, storage location, and language are intentionally hardcoded.
  Ask before adding settings.
- Sign with a stable identity. Ad-hoc signing makes macOS forget the Accessibility and Microphone
  grants on every rebuild.
