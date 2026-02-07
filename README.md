# Sentrywall

A modern macOS application firewall built with Rust and SwiftUI. Monitor, filter, and control your Mac's network connections with a fast, native interface.

## Features

- **Real-time connection monitoring** with process identification
- **Rule-based filtering** — allow or deny connections by process, host, port, protocol
- **GeoIP map** — visualize where your connections go worldwide
- **Bandwidth chart** — live upload/download speed tracking
- **Menu bar popover** — quick access to status, speeds, and denied connections
- **Network Extension** — system-level filtering via macOS Content Filter API
- **Rust core** — high-performance network scanning powered by tokio

## Architecture

```
sentrywall/
├── crates/
│   ├── sentrywall-core     # Connection monitoring, GeoIP, bandwidth
│   ├── sentrywall-rules    # Rule engine, matching, storage
│   ├── sentrywall-gui      # Rust ↔ Swift FFI bridge (swift-bridge)
│   └── sentrywall-tui      # Terminal UI (ratatui)
└── swift/
    └── Sources/
        ├── SentrywallApp/  # SwiftUI macOS app
        └── SentrywallFilter/ # Network Extension filter
```

## Requirements

- macOS 13.0+
- Rust toolchain (stable)
- Xcode Command Line Tools (for `swiftc`)
- GeoLite2-City.mmdb in `data/` (optional, for GeoIP features)

## Building

```bash
# Debug build
./swift/build-gui.sh

# Release build
./swift/build-gui.sh release

# Run
open target/debug/Sentrywall.app
```

### Developer ID Signing (for distribution)

```bash
SIGNING_IDENTITY="Developer ID Application: Your Name (TEAMID)" ./swift/build-gui.sh release
```

### Notarization

```bash
# Store credentials (one-time)
xcrun notarytool store-credentials "AC_PASSWORD" \
  --apple-id "your@email.com" \
  --team-id "TEAMID" \
  --password "app-specific-password"

# Notarize
./scripts/notarize.sh target/release/Sentrywall.app

# Create DMG
./scripts/create-dmg.sh target/release/Sentrywall.app
```

## License

Proprietary. See LICENSE for details.
