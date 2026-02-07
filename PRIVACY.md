# Sentrywall Privacy Policy

**Effective Date: February 2026**

## Summary

Sentrywall is designed with privacy as a core principle. All network monitoring data stays on your Mac. We do not collect, transmit, or store any of your network activity data.

## Data Collection

### What Sentrywall Does NOT Collect

- Network traffic content or metadata
- Connection logs or history
- Process information
- IP addresses you connect to
- Bandwidth usage data
- Geographic location data
- Personal information
- Usage analytics or telemetry

### What Stays on Your Device

All of the following data is processed and stored exclusively on your Mac:

- **Connection snapshots**: Live view of active connections, held in memory only
- **Firewall rules**: Stored locally in `~/Library/Application Support/Sentrywall/`
- **GeoIP lookups**: Performed offline using a local MaxMind database bundled with the app
- **Bandwidth measurements**: Held in memory for the live chart, not persisted
- **Preferences**: Stored in standard macOS UserDefaults on your device

### Network Requests Made by Sentrywall

Sentrywall makes exactly one type of network request:

- **Update check**: On launch (and every 24 hours if enabled), Sentrywall checks `sentrywall.com/api/updates/latest.json` for new versions. This request contains no identifying information beyond a standard HTTP request. You can disable this in Preferences > Updates.

### License Validation

License key validation is performed entirely offline using Ed25519 cryptographic signature verification. No license check network requests are made.

## Network Extension

Sentrywall uses a macOS Network Extension (Content Filter) to inspect and filter network connections at the system level. This extension:

- Examines connection metadata (source/destination addresses, ports, protocols)
- Applies your firewall rules to allow or block connections
- Does NOT inspect packet contents or payload data
- Does NOT transmit any data externally

## Third-Party Services

- **MaxMind GeoLite2**: IP geolocation database bundled locally. No API calls are made to MaxMind servers.
- **LemonSqueezy**: Used for payment processing when purchasing a license. Their privacy policy applies to the checkout process only.

## Changes to This Policy

We will update this policy as needed. Changes will be noted in app release notes.

## Contact

For privacy questions: privacy@sentrywall.com
