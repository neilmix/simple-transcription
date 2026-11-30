#!/bin/bash
# Builds, installs to ~/Applications, and (re)launches. The app registers itself as a login item.
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build-app.sh

DEST="$HOME/Applications/Simple Transcription.app"
pkill -x SimpleTranscription 2>/dev/null && sleep 1 || true
mkdir -p "$HOME/Applications"
rm -rf "$DEST"
cp -R "build/Simple Transcription.app" "$DEST"
open "$DEST"
echo "Installed and launched $DEST"
