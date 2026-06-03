#!/bin/bash
# Build Schedule, repackage the .app bundle, and launch it.
set -e
cd "$(dirname "$0")"

echo "Building (release)…"
swift build -c release

APP="Schedule.app"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/Schedule "$APP/Contents/MacOS/Schedule"
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true

echo "Launching Schedule…"
open "$APP"
