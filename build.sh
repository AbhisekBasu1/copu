#!/bin/zsh
# Builds Copu.app into build/. Pass --run to (re)launch it afterwards.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP=build/Copu.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Copu "$APP/Contents/MacOS/Copu"
cp Support/Info.plist "$APP/Contents/Info.plist"

# Build the checked-in original icon master into an .icns file.
if [ ! -f build/AppIcon.icns ] || [ Support/AppIcon.png -nt build/AppIcon.icns ] || [ Support/makeicon.swift -nt build/AppIcon.icns ]; then
  swift Support/makeicon.swift build/AppIcon.icns Support/AppIcon.png
fi
cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# A fresh clone needs no signing setup. Developers who already have a local
# code-signing identity can opt in so macOS privacy grants survive rebuilds:
# COPU_SIGNING_IDENTITY="Apple Development: …" ./build.sh --run
if [[ -n "${COPU_SIGNING_IDENTITY:-}" ]]; then
  codesign --force --sign "$COPU_SIGNING_IDENTITY" "$APP"
  echo "✓ Signed with $COPU_SIGNING_IDENTITY"
else
  codesign --force --sign - "$APP"
  echo "note: ad-hoc signed; macOS privacy grants may need to be renewed after rebuilds"
fi
echo "✓ Built $APP"

if [[ "${1:-}" == "--run" ]]; then
  pkill -x Copu 2>/dev/null || true
  sleep 0.3
  open "$APP"
  echo "✓ Launched — tap the trackpad with three fingers."
fi
