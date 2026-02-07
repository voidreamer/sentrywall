#!/bin/bash
set -euo pipefail

# Create a distributable DMG for Sentrywall.
#
# Prerequisites:
#   brew install create-dmg
#
# Usage:
#   ./scripts/create-dmg.sh path/to/Sentrywall.app
#   SIGNING_IDENTITY="Developer ID Application: ..." ./scripts/create-dmg.sh path/to/Sentrywall.app

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

SIGNING_IDENTITY="${SIGNING_IDENTITY:-}"

if [ $# -lt 1 ]; then
    echo "Usage: $0 <path/to/Sentrywall.app>"
    exit 1
fi

APP_BUNDLE="$1"

if [ ! -d "$APP_BUNDLE" ]; then
    echo "ERROR: App bundle not found: $APP_BUNDLE"
    exit 1
fi

# Extract version from Info.plist
VERSION=$(defaults read "$APP_BUNDLE/Contents/Info" CFBundleShortVersionString 2>/dev/null || echo "1.0.0")
DMG_NAME="Sentrywall-${VERSION}.dmg"
DMG_PATH="$PROJECT_ROOT/target/${DMG_NAME}"

# Remove existing DMG
rm -f "$DMG_PATH"

echo "==> Creating DMG: $DMG_NAME..."

DMG_ARGS=(
    --volname "Sentrywall"
    --window-pos 200 120
    --window-size 600 400
    --icon-size 100
    --icon "Sentrywall.app" 175 190
    --app-drop-link 425 190
    --hide-extension "Sentrywall.app"
)

# Add background image if available
BG_IMAGE="$PROJECT_ROOT/resources/dmg-background.png"
if [ -f "$BG_IMAGE" ]; then
    DMG_ARGS+=(--background "$BG_IMAGE")
fi

create-dmg "${DMG_ARGS[@]}" "$DMG_PATH" "$APP_BUNDLE"

# Sign DMG if identity is set
if [ -n "$SIGNING_IDENTITY" ]; then
    echo "==> Signing DMG..."
    codesign --force --sign "$SIGNING_IDENTITY" --timestamp "$DMG_PATH"

    echo "==> Notarizing DMG..."
    xcrun notarytool submit "$DMG_PATH" \
        --keychain-profile "${KEYCHAIN_PROFILE:-AC_PASSWORD}" \
        --wait

    echo "==> Stapling DMG..."
    xcrun stapler staple "$DMG_PATH"
fi

echo ""
echo "==> DMG created: $DMG_PATH"
echo "    Size: $(du -h "$DMG_PATH" | cut -f1)"
