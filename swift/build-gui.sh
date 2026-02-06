#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# Configuration
ARCH="$(uname -m)"  # arm64 or x86_64
TARGET="${ARCH}-apple-darwin"
BUILD_MODE="${1:-debug}"
APP_NAME="Sentrywall"

if [ "$BUILD_MODE" = "release" ]; then
    CARGO_FLAGS="--release"
    CARGO_OUT="release"
else
    CARGO_FLAGS=""
    CARGO_OUT="debug"
fi

echo "==> Building sentrywall-gui (Rust staticlib, ${BUILD_MODE})..."
cd "$PROJECT_ROOT"
cargo build -p sentrywall-gui $CARGO_FLAGS

RUST_LIB="$PROJECT_ROOT/target/${CARGO_OUT}/libsentrywall_gui.a"
if [ ! -f "$RUST_LIB" ]; then
    echo "ERROR: Rust static library not found at $RUST_LIB"
    exit 1
fi

GENERATED_DIR="$PROJECT_ROOT/crates/sentrywall-gui/generated"
echo "==> Generated FFI files at: $GENERATED_DIR"

# Collect Swift sources
SWIFT_SOURCES=(
    # Generated swift-bridge support
    "$GENERATED_DIR/SwiftBridgeCore.swift"
    "$GENERATED_DIR/sentrywall-gui/sentrywall-gui.swift"
)

# App sources
while IFS= read -r -d '' file; do
    SWIFT_SOURCES+=("$file")
done < <(find "$SCRIPT_DIR/Sources/SentrywallApp" -name "*.swift" -print0)

echo "==> Compiling Swift (${#SWIFT_SOURCES[@]} files)..."

BUILD_DIR="$PROJECT_ROOT/target/${CARGO_OUT}"
OUTPUT="$BUILD_DIR/${APP_NAME}"

swiftc \
    "${SWIFT_SOURCES[@]}" \
    -import-objc-header "$SCRIPT_DIR/bridging-header.h" \
    -L "$BUILD_DIR" \
    -lsentrywall_gui \
    -framework AppKit \
    -framework SwiftUI \
    -o "$OUTPUT" \
    -parse-as-library \
    -Osize

echo "==> Built: $OUTPUT"
echo ""
echo "Run with: $OUTPUT"
