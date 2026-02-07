#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# Configuration
ARCH="$(uname -m)"  # arm64 or x86_64
TARGET="${ARCH}-apple-darwin"
BUILD_MODE="${1:-debug}"
APP_NAME="Sentrywall"
EXT_BUNDLE_ID="com.sentrywall.filter"

# Signing: set SIGNING_IDENTITY env var for Developer ID, defaults to ad-hoc
SIGNING_IDENTITY="${SIGNING_IDENTITY:--}"

if [ "$BUILD_MODE" = "release" ]; then
    CARGO_FLAGS="--release"
    CARGO_OUT="release"
else
    CARGO_FLAGS=""
    CARGO_OUT="debug"
fi

BUILD_DIR="$PROJECT_ROOT/target/${CARGO_OUT}"
GENERATED_DIR="$PROJECT_ROOT/crates/sentrywall-gui/generated"

# ──────────────────────────────────────────────
# Step 1: Build Rust staticlib
# ──────────────────────────────────────────────
echo "==> Building sentrywall-gui (Rust staticlib, ${BUILD_MODE})..."
cd "$PROJECT_ROOT"
cargo build -p sentrywall-gui $CARGO_FLAGS

RUST_LIB="$BUILD_DIR/libsentrywall_gui.a"
if [ ! -f "$RUST_LIB" ]; then
    echo "ERROR: Rust static library not found at $RUST_LIB"
    exit 1
fi

echo "==> Generated FFI files at: $GENERATED_DIR"

# ──────────────────────────────────────────────
# Step 2: Compile filter extension binary
# ──────────────────────────────────────────────
echo "==> Compiling filter extension..."

# Collect extension sources: SentrywallFilter/ + Shared/
EXT_SOURCES=()
while IFS= read -r -d '' file; do
    EXT_SOURCES+=("$file")
done < <(find "$SCRIPT_DIR/Sources/SentrywallFilter" -name "*.swift" -print0)
while IFS= read -r -d '' file; do
    EXT_SOURCES+=("$file")
done < <(find "$SCRIPT_DIR/Sources/Shared" -name "*.swift" -print0)

EXT_OUTPUT="$BUILD_DIR/${EXT_BUNDLE_ID}"

swiftc \
    "${EXT_SOURCES[@]}" \
    -import-objc-header "$SCRIPT_DIR/Sources/SentrywallFilter/bridging-header.h" \
    -framework NetworkExtension \
    -framework Foundation \
    -o "$EXT_OUTPUT" \
    -module-name SentrywallFilter \
    -Osize

echo "==> Built extension: $EXT_OUTPUT"

# ──────────────────────────────────────────────
# Step 3: Compile main app binary
# ──────────────────────────────────────────────
echo "==> Compiling main app..."

# Collect app sources: SentrywallApp/ + Shared/ + generated bridge files
APP_SOURCES=(
    "$GENERATED_DIR/SwiftBridgeCore.swift"
    "$GENERATED_DIR/sentrywall-gui/sentrywall-gui.swift"
)
while IFS= read -r -d '' file; do
    APP_SOURCES+=("$file")
done < <(find "$SCRIPT_DIR/Sources/SentrywallApp" -name "*.swift" -print0)
while IFS= read -r -d '' file; do
    APP_SOURCES+=("$file")
done < <(find "$SCRIPT_DIR/Sources/Shared" -name "*.swift" -print0)

APP_OUTPUT="$BUILD_DIR/${APP_NAME}"

swiftc \
    "${APP_SOURCES[@]}" \
    -import-objc-header "$SCRIPT_DIR/bridging-header.h" \
    -L "$BUILD_DIR" \
    -lsentrywall_gui \
    -framework AppKit \
    -framework SwiftUI \
    -framework MapKit \
    -framework CoreLocation \
    -framework NetworkExtension \
    -framework SystemExtensions \
    -framework ServiceManagement \
    -lsqlite3 \
    -o "$APP_OUTPUT" \
    -parse-as-library \
    -Osize

echo "==> Built app binary: $APP_OUTPUT"

# ──────────────────────────────────────────────
# Step 4: Assemble .app bundle
# ──────────────────────────────────────────────
echo "==> Assembling .app bundle..."

APP_BUNDLE="$BUILD_DIR/${APP_NAME}.app"
rm -rf "$APP_BUNDLE"

# Main app structure
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp "$APP_OUTPUT" "$APP_BUNDLE/Contents/MacOS/${APP_NAME}"
cp "$SCRIPT_DIR/Plists/App-Info.plist" "$APP_BUNDLE/Contents/Info.plist"

# Copy GeoLite2 database if available
GEODB="$PROJECT_ROOT/data/GeoLite2-City.mmdb"
if [ -f "$GEODB" ]; then
    cp "$GEODB" "$APP_BUNDLE/Contents/Resources/"
fi

# Copy domain blocklists
DOMAIN_LISTS="$PROJECT_ROOT/data/domain-lists"
if [ -d "$DOMAIN_LISTS" ]; then
    cp "$DOMAIN_LISTS"/*.txt "$APP_BUNDLE/Contents/Resources/"
fi

# Copy app icon if available
ICON="$PROJECT_ROOT/resources/AppIcon.icns"
if [ -f "$ICON" ]; then
    cp "$ICON" "$APP_BUNDLE/Contents/Resources/"
fi

# System Extension bundle
EXT_DIR="$APP_BUNDLE/Contents/Library/SystemExtensions/${EXT_BUNDLE_ID}.systemextension"
mkdir -p "$EXT_DIR/Contents/MacOS"
cp "$EXT_OUTPUT" "$EXT_DIR/Contents/MacOS/${EXT_BUNDLE_ID}"
cp "$SCRIPT_DIR/Plists/Filter-Info.plist" "$EXT_DIR/Contents/Info.plist"

echo "==> Bundle assembled: $APP_BUNDLE"

# ──────────────────────────────────────────────
# Step 5: Code sign (inner-to-outer)
# ──────────────────────────────────────────────
if [ "$SIGNING_IDENTITY" = "-" ]; then
    echo "==> Code signing (ad-hoc)..."
else
    echo "==> Code signing (Developer ID: $SIGNING_IDENTITY)..."
fi

# Strip extended attributes (resource forks, quarantine) that block signing
xattr -cr "$APP_BUNDLE"

SIGN_FLAGS=(--force --sign "$SIGNING_IDENTITY")

# Add hardened runtime and timestamp for Developer ID (required for notarization)
if [ "$SIGNING_IDENTITY" != "-" ]; then
    SIGN_FLAGS+=(--options runtime --timestamp)
fi

# Sign extension first (inner)
# Entitlements require a real Developer ID; skip for ad-hoc builds
if [ "$SIGNING_IDENTITY" != "-" ]; then
    codesign "${SIGN_FLAGS[@]}" \
        --entitlements "$SCRIPT_DIR/Entitlements/Filter.entitlements" \
        --identifier "$EXT_BUNDLE_ID" \
        "$EXT_DIR"
else
    codesign "${SIGN_FLAGS[@]}" \
        --identifier "$EXT_BUNDLE_ID" \
        "$EXT_DIR"
fi

# Strip any xattrs added by inner signing before outer sign
xattr -cr "$APP_BUNDLE"

# Sign main app (outer)
if [ "$SIGNING_IDENTITY" != "-" ]; then
    codesign "${SIGN_FLAGS[@]}" \
        --entitlements "$SCRIPT_DIR/Entitlements/App.entitlements" \
        --identifier "com.sentrywall.app" \
        "$APP_BUNDLE"
else
    codesign "${SIGN_FLAGS[@]}" \
        --identifier "com.sentrywall.app" \
        "$APP_BUNDLE"
fi

echo "==> Signing complete"

# ──────────────────────────────────────────────
# Done
# ──────────────────────────────────────────────
echo ""
echo "==> Built: $APP_BUNDLE"
echo ""
echo "Run with: open $APP_BUNDLE"
