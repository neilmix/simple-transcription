#!/bin/bash
# Builds and code-signs "build/Simple Transcription.app".
#
# A stable signing identity keeps macOS privacy permissions (Accessibility, Microphone)
# valid across rebuilds. Defaults to the first "Apple Development" identity in the keychain;
# override with CODESIGN_IDENTITY="..." (use "-" for ad-hoc, which loses permissions on rebuild).
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/Simple Transcription.app"
IDENTITY="${CODESIGN_IDENTITY:-$(security find-identity -v -p codesigning | grep -m1 'Apple Development' | sed -E 's/.*"(.*)"/\1/' || true)}"
if [ -z "$IDENTITY" ]; then
  echo "No 'Apple Development' signing identity found; set CODESIGN_IDENTITY." >&2
  exit 1
fi

swift build -c release --disable-sandbox
BIN="$(swift build -c release --disable-sandbox --show-bin-path)/SimpleTranscription"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp "$BIN" "$APP/Contents/MacOS/SimpleTranscription"
codesign --force --sign "$IDENTITY" "$APP"
codesign --verify --strict "$APP"
echo "Built $APP (signed by: $IDENTITY)"
