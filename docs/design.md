# Design

## Requirements and decisions

| Topic | Decision |
|---|---|
| Form | Menu-bar app (`LSUIElement`, no Dock icon), launched at login via `SMAppService.mainApp` |
| Engine | Apple SpeechAnalyzer + `SpeechTranscriber` (`.progressiveTranscription` preset), en-US only, fully on-device |
| Audio | Captured with `AVAudioEngine` only while a session is active, streamed to the analyzer, never written to disk |
| Hold hotkey | Hold Fn/Globe (hardcoded). Live overlay; on release: save, then insert or copy |
| Toggle hotkey | Fn + Shift starts; Fn + Shift again stops. Small pulsing indicator. Save + copy, never insert |
| Cancel | Escape cancels either mode without saving (Escape is swallowed) |
| Insertion | Paste via synthetic Cmd+V, then restore the user's previous clipboard |
| Unsure focus | Paste anyway and leave the transcript on the clipboard, with a confirmation toast |
| No focus | Copy to clipboard and show a confirmation toast |
| Storage | iCloud Drive: `~/Library/Mobile Documents/com~apple~CloudDocs/Transcripts/YYYY-MM/YYYY-MM-DD_HHMMSS.md`, one file per transcript |
| Skips | Empty and cancelled transcripts are not saved |
| Review | Search window from the menu bar: keyword search, list, preview, copy. Headers use smart dates ("10:09 AM", "Yesterday at …", "Saturday at …", "2 weeks ago Wednesday at …", "3 months ago …", "1 year ago …"; weeks are calendar weeks) with the full date and time in small text below |
| Toggle indicator | Pulsing red dot, top center of the screen under the mouse |
| Branching | Work directly on `main` |

## Hotkey semantics (`HotkeyStateMachine`)

- Fn press (edge) while idle: start a hold session, or a toggle session if Shift is down.
- Shift pressed while holding Fn: convert the hold to toggle mode.
- Fn released during a hold: finish, or cancel if held < 0.25 s (accidental tap).
- Any other key during a hold: cancel and let the key through (preserves Fn+Arrow, Fn+Delete, F-keys).
  Escape is additionally swallowed.
- During toggle: Fn alone is ignored; Fn + Shift (in either key order) finishes; Escape cancels (swallowed); typing passes through.

Fn state comes from `CGEventFlags.maskSecondaryFn` on `flagsChanged` events in a CGEventTap. The tap is
an active (not listen-only) tap so it can swallow Escape, which requires the Accessibility permission.
Fn events themselves are not swallowed, so macOS's own Globe-key action must be set to "Do Nothing".

## Focus detection (`TextInserter.focusState`)

The app asks the frontmost application's AX element for `AXFocusedUIElement`:
- `noValue` means no focus, so the transcript is copied only.
- Role `AXTextField`, `AXTextArea`, `AXComboBox` or `AXSearchField`, or an element with
  `AXEditableAncestor` or a settable `AXSelectedTextRange`, means a text field, so it pastes and
  restores the clipboard.
- Anything else, or an AX error, means unknown, so it pastes and keeps the transcript on the clipboard.

Before asking, it sets `AXManualAccessibility` on the app so Electron/Chromium apps expose their AX tree.

## Speech pipeline

- On launch: resolve the en-US locale, then `AssetInventory.reserve(locale:)`. **Reserving is required;
  `downloadAndInstall()` fails with an opaque error without it.** If the model isn't installed, download
  it, then cache `bestAvailableAudioFormat`.
- Per session: a new `SpeechAnalyzer` (model retention `.processLifetime` keeps the model warm), and a
  fresh `AVAudioEngine` so the current default input device is used. Mic buffers are converted with
  `AVAudioConverter` to the analyzer's format and fed through an `AsyncStream<AnalyzerInput>`.
- Results: volatile results replace the in-progress tail; final results are appended
  (`TranscriptAccumulator`). On finish, `finalizeAndFinishThroughEndOfInput()` flushes the remainder.
- Hotkey actions are serialized through a task chain, so a release that arrives while a session is still
  starting is handled after the start completes.

## Permissions

- Accessibility (event tap and synthetic paste). Polled every 2 s after launch; the tap starts once it's granted.
- Microphone.
- Code signing: built with a stable "Apple Development" identity so the permission grants survive rebuilds.

## Known limitations

- Paste uses virtual keycode 9 (ANSI "V"). Keyboard layouts where Cmd+V isn't on that key (e.g. Dvorak)
  may not paste.
- Focus detection is heuristic; some apps (terminals, some Electron apps) land in "unknown".
- iCloud "Optimize Mac Storage" may evict old transcripts. Reading an evicted file downloads it on demand,
  so the first search after eviction may be slow. There is no public API to pin the folder as
  "Keep Downloaded"; do that manually in Finder if desired.
- The search window loads every transcript into memory, which is fine for thousands of files.
