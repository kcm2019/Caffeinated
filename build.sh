#!/usr/bin/env bash
# Build Caffeinated (Release, ad-hoc signed) into ./build/Caffeinated.app.
#
# Usage: ./build.sh
set -euo pipefail

cd "$(dirname "$0")"

if ! command -v xcodebuild >/dev/null 2>&1; then
    echo "error: xcodebuild not found." >&2
    echo "Install Xcode from the App Store, then run:" >&2
    echo "  sudo xcode-select -s /Applications/Xcode.app/Contents/Developer" >&2
    echo "(Command Line Tools alone are not enough for the .app bundle;" >&2
    echo " 'swift build' via Package.swift works with CLT only, but yields" >&2
    echo " a bare executable without LSUIElement / bundle identity.)" >&2
    exit 1
fi

if ! xcodebuild -version >/dev/null 2>&1; then
    echo "error: xcodebuild is present but not usable." >&2
    echo "Point xcode-select at a full Xcode install:" >&2
    echo "  sudo xcode-select -s /Applications/Xcode.app/Contents/Developer" >&2
    exit 1
fi

DERIVED_DATA="$(pwd)/build/DerivedData"
mkdir -p build

echo "==> Building Caffeinated (Release, ad-hoc signed)..."
xcodebuild \
    -project Caffeinated.xcodeproj \
    -scheme Caffeinated \
    -configuration Release \
    -derivedDataPath "$DERIVED_DATA" \
    build

APP_PATH="$DERIVED_DATA/Build/Products/Release/Caffeinated.app"
if [[ ! -d "$APP_PATH" ]]; then
    echo "error: build finished but Caffeinated.app not found at:" >&2
    echo "  $APP_PATH" >&2
    find "$DERIVED_DATA" -name "Caffeinated.app" -maxdepth 6 >&2 || true
    exit 1
fi

rm -rf build/Caffeinated.app
cp -R "$APP_PATH" build/Caffeinated.app

echo ""
echo "==> Done: $(pwd)/build/Caffeinated.app"
echo ""
echo "Run it:"
echo "  open build/Caffeinated.app"
echo "Caffeinated is a menu-bar app (no Dock icon) — look for the coffee"
echo "cup in the menu bar, top-right of the screen. Left-click toggles,"
echo "right-click opens the menu."
echo ""
echo "Install the CLI (optional):"
echo "  sudo ln -sf \"$(pwd)/build/Caffeinated.app/Contents/MacOS/Caffeinated\" /usr/local/bin/caffeinated"
echo "  caffeinated on 2h"
echo ""
echo "Note: the app is ad-hoc signed. Moving it to /Applications is"
echo "recommended if you use Launch at Login."
