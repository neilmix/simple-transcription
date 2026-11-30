# Simple Transcription

A bare-bones macOS menu-bar app for on-device speech transcription. It uses Apple's
SpeechAnalyzer (macOS 26+). Nothing is sent off the Mac, and audio is never written to disk.

## Usage

| Action | What happens |
|---|---|
| **Hold Fn (🌐)** | A live transcript overlay appears near the bottom of the screen. On release, the transcript is saved and pasted into the focused text field. If no field has focus, it is copied to the clipboard and a "Copied to clipboard" confirmation appears. |
| **Fn + Shift** (either key order) | Starts toggle mode: a small pulsing red dot appears at the top center of the screen. Press **Fn + Shift** again to stop. The transcript is saved and copied to the clipboard; it is never inserted. |
| **Escape** (during either mode) | Cancels. Nothing is saved, and the Escape keystroke is swallowed. |
| Menu bar icon › **Search Transcripts…** | Opens a window to browse and keyword-search past transcripts, with a copy button. |

Details:
- Taps of Fn shorter than 0.25 s are ignored.
- Pressing any other key while holding Fn (e.g. Fn+Arrow) cancels the hold, so Fn shortcuts still work.
- Pressing Shift while holding Fn converts a hold into toggle mode.
- When pasting into a known text field, your previous clipboard contents are restored afterwards.
  If the app can't tell whether the focused element accepts text, it pastes anyway and leaves the
  transcript on the clipboard (with a confirmation).
- Empty and cancelled transcripts are not saved.

## Transcripts

Transcripts are stored in iCloud Drive, one Markdown file per transcript, in a folder per month:

```
~/Library/Mobile Documents/com~apple~CloudDocs/Transcripts/
  2026-11/
    2026-11-30_143207.md
```

Each file:

```
# 2026-11-30 14:32:07 · hold · 0:42

<transcript text>
```

Because they are plain files, `grep -ri "word" ~/Library/Mobile\ Documents/com~apple~CloudDocs/Transcripts` works too.

## Install

Requirements: macOS 26+, Xcode (Swift 6) and an "Apple Development" code-signing identity in your keychain.

```sh
./scripts/install.sh
```

This builds `build/Simple Transcription.app`, signs it, copies it to `~/Applications`, and launches
it. The app registers itself to launch at login.

The app is signed with the first "Apple Development" identity in your keychain. To pick a specific one,
run `CODESIGN_IDENTITY="Apple Development: …" ./scripts/install.sh`. Use the same identity every time:
changing it makes macOS drop the Accessibility and Microphone grants.

### One-time setup

1. **Accessibility:** System Settings › Privacy & Security › Accessibility › enable *Simple Transcription*.
   Needed for the global hotkey and for pasting.
2. **Microphone:** allow it when prompted.
3. **Fn key:** System Settings › Keyboard › "Press 🌐 key to" › **Do Nothing**. Otherwise macOS also
   reacts to Fn (emoji picker, input source, or dictation). Also make sure macOS Dictation's shortcut
   isn't "Press 🌐 twice".
4. **Speech model:** the English on-device model downloads automatically on first launch if it isn't already installed.

The menu bar icon shows a ⚠️ item for any setup step that is still missing.

## Development

See [CLAUDE.md](CLAUDE.md) and [docs/design.md](docs/design.md).

```sh
swift test --disable-sandbox        # unit tests (core logic)
swift build --disable-sandbox       # debug build
.build/debug/SimpleTranscription --transcribe-file some.aiff   # run audio through the speech pipeline
```
