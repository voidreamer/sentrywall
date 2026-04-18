# Sentrywall v1.0 Launch TODO

## Phase 0: Apple Developer Program (BLOCKER - do first)

- [ ] Enroll at developer.apple.com/programs ($99/year)
  - Takes 24-48h, can take up to 2 weeks
- [ ] Request Network Extension entitlement at developer.apple.com/contact/request/network-extension/
  - Explain: macOS content-filter firewall, similar to Little Snitch/LuLu
  - Entitlement: `com.apple.developer.networking.networkextension` with `content-filter-provider`
  - Typically 2-5 business days, can be weeks
- [ ] Once approved: create Developer ID Application certificate
- [ ] Register App IDs: `com.sentrywall.app`, `com.sentrywall.filter`
- [ ] Create provisioning profiles with NE entitlement

## Signing & Distribution

- [ ] Store notarization credentials:
  ```
  xcrun notarytool store-credentials "AC_PASSWORD" \
    --apple-id "your@email.com" \
    --team-id "TEAMID" \
    --password "app-specific-password"
  ```
- [ ] Test signed build:
  ```
  SIGNING_IDENTITY="Developer ID Application: Name (TEAMID)" ./swift/build-gui.sh release
  ```
- [ ] Test notarization: `./scripts/notarize.sh target/release/Sentrywall.app`
- [ ] Test DMG creation: `./scripts/create-dmg.sh target/release/Sentrywall.app`

## Licensing Setup

- [ ] Generate Ed25519 keypair (private key stays on server, public key goes in app)
- [ ] Replace `REPLACE_WITH_YOUR_ED25519_PUBLIC_KEY_BASE64` in `crates/sentrywall-gui/src/license.rs`
- [ ] Create LemonSqueezy account
- [ ] Create product ($29 one-time, "Sentrywall")
- [ ] Enable license key generation on the product
- [ ] Set up webhook -> license signing endpoint (Cloudflare Worker or similar)
- [ ] Test license activation end-to-end with a real key

## Design Assets

- [ ] Design app icon (1024x1024 source PNG, shield/network motif, blue/dark scheme)
- [ ] Generate `resources/AppIcon.icns` from source PNG via `iconutil`
- [ ] Design `resources/dmg-background.png` (600x400, Sentrywall branding)

## Website & Payment

- [ ] Build landing page: hero + screenshot + features + pricing + download
  - Static site on Netlify/Vercel
- [ ] Embed LemonSqueezy checkout link
- [ ] Host update manifest at `sentrywall.com/api/updates/latest.json`:
  ```json
  { "version": "1.0.0", "url": "https://sentrywall.com/download", "notes": "Initial release" }
  ```
- [ ] Publish privacy policy at sentrywall.com/privacy (content in PRIVACY.md)
- [ ] Set up feedback@sentrywall.com and privacy@sentrywall.com email

## Pre-Launch Testing

- [ ] Clean install test on fresh macOS (no prior Sentrywall data)
- [ ] Onboarding flow works end-to-end
- [ ] Extension install + approval flow works
- [ ] Rules CRUD + blocking verified
- [ ] License activation works with test key
- [ ] Trial expires correctly after 14 days (test by manipulating first_launch date)
- [ ] Update check finds newer version
- [ ] Notifications fire for blocked connections
- [ ] No crashes during 1-hour test
- [ ] App icon displays at all sizes
- [ ] DMG opens correctly with drag-to-Applications layout

## Known Limitations (post-review)

- [ ] **Country rules only enforced in-app**: the Network Extension doesn't have
      access to the GeoIP database, so `.country(code)` host matchers are
      skipped in the NE (logged as a warning; see `RuleMatcher.swift`). Full
      fix: export a country→CIDR list on rule change from the Rust side using
      `maxminddb::Reader::within`, write it next to `rules.json`, and match
      against it in `RuleMatcher.swift`.
- [ ] **No Swift unit tests**: all Rust crates have unit tests; Swift side is
      currently covered only by manual QA.

## Launch

- [ ] Build final signed, notarized DMG
- [ ] Upload to website
- [ ] LemonSqueezy product set to live
- [ ] Test real purchase flow
- [ ] Announce: Product Hunt, Hacker News, r/macapps, r/netsec
- [ ] Consider $19 launch discount for first 30 days
