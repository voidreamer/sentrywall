# Sentrywall Roadmap

## Phase 1: Ship-Ready (v1.0)

Core features needed before first release.

### Stability & UX
- [ ] Auto-start on login (Login Items API or LaunchAgent)
- [ ] First-launch permission wizard (Network Extension approval + Full Disk Access)
- [ ] Crash recovery — auto-restart network extension if it dies
- [ ] Sparkle integration for auto-updates (outside App Store)
- [ ] Onboarding tutorial (3-4 screens explaining what the app does)

### Rules & Filtering
- [ ] Ship default blocklists (ads, trackers, malware) — curated, pre-loaded
- [ ] Blocklist auto-update (daily/weekly sync from remote sources)
- [ ] Import rules (complement existing RuleExporter)
- [ ] Allowlist-only mode — block everything except explicitly allowed (paranoid mode)
- [ ] "New connection" prompt — first time a process connects, ask allow/deny
- [ ] DNS-level blocking (not just connection filtering)

### Notifications
- [ ] First-time connection alerts ("Slack is connecting to analytics.slack.com for the first time")
- [ ] Denied connection summary (periodic digest)
- [ ] Suspicious activity alerts (sudden spike in connections, unusual ports)

### Distribution
- [ ] Landing page (GitHub Pages or standalone)
- [ ] Screenshots and demo video
- [ ] Privacy policy
- [ ] License/subscription system (Gumroad, Paddle, or LemonSqueezy)
- [ ] Notarized DMG for direct download

---

## Phase 2: Map Upgrades (v1.1)

Turn the map into the flagship feature.

### Visual Enhancements
- [ ] Animated arcs — lines travel from your location to destination (flight tracker style)
- [ ] Traffic volume lines — thickness based on bandwidth per connection
- [ ] Live pulse animations — connections light up on activity, fade over time
- [ ] Cluster bubbles — group nearby connections, show count, expand on click
- [ ] Home base pin — your location with shield icon
- [ ] CDN waypoints — show when traffic routes through Cloudflare/Akamai/AWS

### Data Overlays
- [ ] Threat heatmap — shade countries by denied connection count
- [ ] Country risk scoring — color regions by reputation (botnet origins, etc.)
- [ ] "First contact" glow — highlight when traffic goes to a new country for first time
- [ ] Traceroute visualization — show actual network hops, not just endpoints

### The Killer Feature
- [ ] **Time slider** — scrub through last 24h, watch connections light up as timelapse
  - Play/pause controls
  - Speed adjustment (1x, 5x, 10x)
  - "Here's what your Mac did while you slept"
  - This is the screenshot that sells the app

### Map Interactions
- [ ] Click country → option to block all traffic from that region
- [ ] Click connection arc → show process, rule, bandwidth details
- [ ] Right-click → create rule from connection
- [ ] Zoom into regions for dense connection areas

---

## Phase 3: Power User Features (v1.2)

### Profiles & Modes
- [ ] Protection profiles — Work (strict), Home (relaxed), Travel (paranoid)
- [ ] Auto-switch profiles based on network (Wi-Fi SSID, VPN detection)
- [ ] Schedule-based rules (block social media during work hours)

### Analytics & Insights
- [ ] Per-app bandwidth stats over time ("Chrome used 2GB this week")
- [ ] Daily/weekly usage reports
- [ ] Top talkers dashboard (which processes use most bandwidth)
- [ ] Connection frequency analysis (which hosts are contacted most)
- [ ] Data export (CSV/JSON) for analysis

### Advanced Filtering
- [ ] Regex hostname matching
- [ ] User-defined categories (group rules: "Social Media", "Dev Tools", etc.)
- [ ] Temporary rules (allow for 1 hour, then revert)
- [ ] Rate limiting per process/host

### TUI Enhancements
- [ ] Headless mode for servers (TUI-only, no SwiftUI)
- [ ] Remote monitoring via SSH
- [ ] CLI for rule management (`sentrywall allow slack`, `sentrywall deny --country CN`)

---

## Phase 4: Ecosystem (v2.0)

### Cloud & Multi-Device
- [ ] Sync rules across Macs (iCloud or custom backend)
- [ ] Family/team sharing (admin sets base rules)
- [ ] Central dashboard for fleet management

### Community
- [ ] Community blocklist marketplace
- [ ] Share/import rule sets
- [ ] Public threat intelligence feed

### Integrations
- [ ] Shortcuts/Automator actions
- [ ] Webhook on events (connect to Slack, Discord, etc.)
- [ ] SIEM export (syslog, CEF format)

---

## Competitive Positioning

| Feature | Little Snitch ($59) | Lulu (free) | Sentrywall |
|---------|-------------------|-------------|------------|
| Modern UI | Dated | Basic | SwiftUI native |
| Performance | Good | Good | Rust core |
| GeoIP Map | Basic | No | Animated + timelapse |
| Blocklists | Manual | No | Curated + auto-update |
| TUI mode | No | No | Yes |
| Price | $59 one-time | Free | TBD |
| Open source | No | Yes | TBD |

### Pricing Ideas
- **Freemium**: Free with 10 rules, paid unlocks unlimited + map + analytics
- **One-time**: $29-39 (undercut Little Snitch)
- **Subscription**: $2-3/mo or $24/yr (lower barrier)
- **Indie bundle**: Partner with other Mac utilities

---

## Tech Debt & Quality
- [ ] Unit tests for rule engine
- [ ] Integration tests for network extension
- [ ] CI pipeline (GitHub Actions — build, test, notarize)
- [ ] Crash reporting (Sentry or similar)
- [ ] Performance benchmarks (connection throughput, memory usage)
