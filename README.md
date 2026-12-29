# WireLens

> **Native iOS HTTP/HTTPS debugging proxy, traffic inspector, API client, and developer toolbox** — built with pure Swift & SwiftUI for iOS 16+ (iPhone & iPad), zero external dependencies, 100% local SQLite storage, and dual sideload-friendly builds.

---

## Which IPA Should I Download?

Every CI build produces **two unsigned IPAs** plus the complete source archive:

| File | Network Extension (`NEPacketTunnelProvider`) | Best For |
| --- | --- | --- |
| **`WireLens-Sideload-unsigned.ipa`** | Excluded (zero restricted entitlements) | **SideStore, AltStore, eSign, Feather, free Apple ID, and public/enterprise certs with DNS anti-revoke** (Manual Proxy mode) |
| **`WireLens-Full-unsigned.ipa`** | Included (`WireLensTunnel.appex`) | **Paid Apple Developer accounts, TrollStore, and enterprise certs** with `packet-tunnel-provider` entitlement |
| **`WireLens-Source.zip`** | Full XcodeGen project | Building locally in Xcode |

---

## Feature Overview

### 1. Traffic Capture & Inspection
- **Dual capture modes**:
  - **Manual Proxy Mode** — On-device `Network.framework` HTTP/HTTPS/WebSocket proxy server (works everywhere, no VPN entitlement needed).
  - **VPN / Packet Tunnel Mode** — `NEPacketTunnelProvider` extension routing device-wide HTTP/HTTPS traffic via `NEProxySettings` with graceful fallback to Manual Proxy mode.
- **On-device Root CA** — Pure Swift ECDSA P-256 X.509 v3 Root CA + dynamic per-host TLS leaf certificates with Keychain `SecIdentity` pairing (no OpenSSL dependency).
- **One-tap `.mobileconfig` profile** served locally at `http://wirelens.local/ssl` (plus `.pem` and `.pac` auto-config endpoints).
- **Request/Response Inspector** — Tabs for **Overview, Headers, Body (Pretty / JSON Tree / Raw / Hex), Cookies, Timing Waterfall, Raw, and WebSocket Frames**.
- **Syntax Highlighting** — JSON, XML/HTML, GraphQL, Form Data, and raw HTTP.
- **Search & Filters** — URL, method, status code category, content type, domain, keyword in headers/body, and regex.
- **Timeline or Domain-grouped feed**, pinned/favorite requests, and **HAR 1.2 export/import**.

### 2. Debugging Rules
- **Breakpoints** — Pause live requests/responses, edit method/status/headers/body, then Continue or Drop.
- **Map Local** — Mock responses with custom status codes, headers, bodies, local files, and simulated latency.
- **Block List** — Return `403`, `404`, or close sockets for matching wildcard/regex rules.
- **Rewrite Rules** — Add/remove headers, find/replace bodies (plain or regex), override status codes, or redirect URLs.
- **JavaScript Scripting** — Native `JavaScriptCore` engine supporting `onRequest` / `onResponse` hooks with built-in snippets and live testing.
- **SSL Proxying List** — Per-host Decrypt vs Passthrough rules for certificate-pinned apps.
- **No Caching & Network Throttle** — Strip cache headers and simulate Fast Wi-Fi / 4G LTE / Slow 3G / 2G Edge latency.

### 3. Developer Toolbox
- **Repeater** — Edit and resend any captured request unlimited times with run history pills.
- **Batch Runner** — Generic parameterized QA runner (`§placeholder§` template with user-supplied value lists or numeric ranges + CSV export).
- **Decoder** — Base64, URL, Hex, HTML, JWT decoder, SHA-256 / SHA-1 / MD5, JSON Pretty/Minify, Unicode Escape, with output chaining.
- **Comparer** — LCS line-by-line diff viewer with `+` / `-` counts and quick A/B handoff.
- **Site Map** — Hierarchical domain → endpoint tree.
- **Statistics** — Native Swift Charts for status distribution, top hosts, average latency, and transfer volume.

### 4. API Client (HTTPBot-style)
- Full request composer (all HTTP methods, query params, headers, JSON/Raw/Form/GraphQL bodies).
- Authentication helpers: **Bearer, Basic, API Key, JWT preview, and OAuth 2.0**.
- **Collections** and **Environments** with `{{variable}}` substitution and secret masking.
- **cURL import & export**.
- **iOS Shortcuts (`AppIntents`)** action for automated HTTP requests.

### 5. Security, Privacy & Multi-Device
- **100% Local-only SQLite3 storage** — Zero analytics, zero external servers.
- **Face ID / Touch ID / Passcode lock**.
- **QR Code Connect** — Share LAN proxy & CA profile URLs to pair secondary phones/tablets.
- Adaptive **Dark & Light Mode** + **iPad `NavigationSplitView`**.

---

## How to Build Locally (macOS)

1. Install [XcodeGen](https://github.com/yonaskolb/XcodeGen):
   ```bash
   brew install xcodegen
   ```
2. Generate the Xcode project:
   ```bash
   xcodegen generate
   open WireLens.xcodeproj
   ```
3. Choose either the **`WireLensSideload`** scheme (no VPN entitlement required) or **`WireLens`** (requires paid Apple Developer Program for Network Extensions), select your Team under **Signing & Capabilities**, and press **Run**.

---

## How to Sideload

### SideStore / AltStore (Free Apple ID)
1. Download **`WireLens-Sideload-unsigned.ipa`** from the latest GitHub Release.
2. Open it in **SideStore** or **AltStore** and tap **Install**.
3. Trust your Apple ID profile in **Settings → General → VPN & Device Management**.
4. Enable **Developer Mode** if prompted, then launch **WireLens**.

### eSign / Feather / Enterprise Certificate (+ DNS Bypass)
1. Import **`WireLens-Sideload-unsigned.ipa`** (or `WireLens-Full-unsigned.ipa` if your certificate includes the `packet-tunnel-provider` entitlement).
2. Select your `.p12` + `.mobileprovision` certificate, sign the IPA, and install.
3. Follow your DNS anti-revoke setup as usual.

### TrollStore
- Both `WireLens-Full-unsigned.ipa` and `WireLens-Sideload-unsigned.ipa` install permanently with TrollStore.

---

## How to Trust the Root CA & Start Capturing

1. Open **WireLens → Traffic** and tap **Start** (defaults to Manual Proxy on port `9090`).
2. Go to **Settings → Wi-Fi → (i) → Configure Proxy → Manual**, enter the **IP** and **Port** shown in WireLens, and save.
3. In WireLens, tap **Trust CA → Install Profile** (or open `http://wirelens.local/ssl` in Safari) to download the `.mobileconfig` profile.
4. Open **Settings → General → VPN & Device Management → WireLens Root CA → Install**.
5. Open **Settings → General → About → Certificate Trust Settings** and toggle **ON** `WireLens Root CA`.
6. Return to WireLens — HTTPS requests will now be decrypted and displayed live!
   *(Tip: Disable Wi-Fi Manual Proxy when finished debugging so normal browsing doesn't wait for WireLens.)*

---

## License

MIT License. Built for legitimate software debugging, API development, and QA testing on your own devices and authorized endpoints.
