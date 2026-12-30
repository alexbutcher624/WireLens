# WireLens v2.0

> **Native iOS HTTP/HTTPS debugging proxy, built-in intercepting browser, API client, and developer toolbox** — pure Swift & SwiftUI for iOS 16+ (iPhone & iPad), zero third-party dependencies, 100% local SQLite storage, and dual sideload-friendly unsigned IPAs.

---

## Which IPA Should I Download?

| File | Network Extension (`NEPacketTunnelProvider`) | Best For |
| --- | --- | --- |
| **`WireLens-Sideload-unsigned.ipa`** | Excluded (zero restricted entitlements) | **SideStore, AltStore, eSign, Feather, free Apple ID, and public/enterprise certs** (Built-in Browser + Manual Proxy mode) |
| **`WireLens-Full-unsigned.ipa`** | Included (`WireLensTunnel.appex`) | **Paid Apple Developer accounts, TrollStore, and enterprise certs** with `packet-tunnel-provider` entitlement |
| **`WireLens-Source.zip`** | Complete XcodeGen project | Building locally in Xcode |

---

## What's New in v2.0
- **Built-in Intercepting Browser (`Browser` tab)** — Captures `fetch()`, `XMLHttpRequest`, and page loads straight into **Traffic** with **zero Wi-Fi proxy setup, zero VPN entitlement, and zero Root CA required**!
- **1-Tap Root CA Profile Install** — Always-on local HTTP server (`127.0.0.1:9099/ssl`) lets you tap **"1-Tap Install Profile in Safari"** directly inside WireLens without juggling Share Sheets or files, plus live **TLS Self-Test** diagnostics!
- **Automatic HTTP Response Decompression** — Native **`gzip` (`zlib`), `deflate`, and Brotli (`COMPRESSION_BROTLI`)** decoding so JSON/HTML/XML bodies are always readable instead of binary gibberish.
- **Redesigned UI + AMOLED Black Theme** — Live telemetry capture bar (`Reqs · Err · Data · Avg ms`), left-edge HTTP status color rails, auto-populated top domain filter chips, color tags & comments, live pause/resume, and haptic feedback.
- **Upgraded Flow Inspector** — Live **HTML & Image Preview**, **JSONPath Query evaluator** (`$.services[*].name`), **in-body search**, **Table / Raw Text headers toggle**, **AES-CBC / AES-ECB payload decryptor**, and **Multi-Language Code Generator** (`cURL`, `Swift URLSession`, `Python requests`, `JS fetch`, `Go`, `Raw HTTP`).
- **Fixed Navigation & Quick Rules** — Tapping **Repeater / Decoder / Comparer / Settings / Cert Wizard / Connection Log** now navigates directly into the target screen. Swipe or context-menu any flow to create a **Map Local mock**, **Breakpoint**, or **Block rule** in one tap.
- **New Tools**: **Map Remote** (prod → staging redirect), **DNS / Hosts Override**, **WebSocket Lab** (live `wss://` client), **Postman v2.1 Collection Import**, **GraphQL Schema Introspection**, and live **Connection Log** console (`INFO / TLS / RULE / ERR`).

---

## Easy 1-Tap Root CA Setup (For Wi-Fi Manual Proxy Mode)
1. Open **WireLens → Traffic** and tap the **Shield icon** (or **Tools → Root CA Wizard**).
2. Tap **"1-Tap Install Profile in Safari"** — Safari opens immediately to `http://127.0.0.1:9099/ssl` and shows iOS's native profile download prompt. Tap **Allow**.
3. Open **Settings → General → VPN & Device Management → WireLens Root CA → Install**.
4. Open **Settings → General → About → Certificate Trust Settings** and toggle **ON** `WireLens Root CA`.
5. Tap **Start** in WireLens, then point **Settings → Wi-Fi → (i) → Configure Proxy → Manual** to the IP and Port shown in the Capture Bar.

*(Tip: Just want to debug a web app/API fast with zero setup? Switch straight to the **Browser** tab — every `fetch`/`XHR` is captured immediately!)*

---

## Build Locally (macOS)
```bash
brew install xcodegen
xcodegen generate
open WireLens.xcodeproj
```
Choose **`WireLensSideload`** (no VPN entitlement) or **`WireLens`** (requires Network Extension capability).

---

## License
MIT License. Built for legitimate software debugging, API development, and QA testing on your own devices and authorized endpoints.
