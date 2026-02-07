#!/bin/bash
set -euo pipefail

# Notarize a Sentrywall .app bundle.
#
# Prerequisites:
#   xcrun notarytool store-credentials "AC_PASSWORD" \
#     --apple-id "your@email.com" \
#     --team-id "TEAMID" \
#     --password "app-specific-password"
#
# Usage:
#   ./scripts/notarize.sh path/to/Sentrywall.app
#   KEYCHAIN_PROFILE=MyProfile ./scripts/notarize.sh path/to/Sentrywall.app

KEYCHAIN_PROFILE="${KEYCHAIN_PROFILE:-AC_PASSWORD}"

if [ $# -lt 1 ]; then
    echo "Usage: $0 <path/to/Sentrywall.app>"
    exit 1
fi

APP_BUNDLE="$1"

if [ ! -d "$APP_BUNDLE" ]; then
    echo "ERROR: App bundle not found: $APP_BUNDLE"
    exit 1
fi

APP_NAME="$(basename "$APP_BUNDLE" .app)"
ZIP_PATH="${APP_BUNDLE%.app}.zip"

echo "==> Creating zip for notarization..."
ditto -c -k --keepParent "$APP_BUNDLE" "$ZIP_PATH"

echo "==> Submitting to Apple notary service..."
xcrun notarytool submit "$ZIP_PATH" \
    --keychain-profile "$KEYCHAIN_PROFILE" \
    --wait

echo "==> Stapling notarization ticket..."
xcrun stapler staple "$APP_BUNDLE"

echo "==> Verifying notarization..."
spctl --assess --verbose=4 "$APP_BUNDLE"

# Clean up zip
rm -f "$ZIP_PATH"

echo ""
echo "==> Notarization complete: $APP_BUNDLE"
