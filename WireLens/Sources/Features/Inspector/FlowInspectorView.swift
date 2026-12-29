import SwiftUI

struct FlowInspectorView: View {
    let flow: CapturedFlow
    @EnvironmentObject var appState: AppState
    @Environment(\.colorScheme) var colorScheme

    enum Tab: String, CaseIterable, Identifiable {
        case overview = "Overview"
        case headers = "Headers"
        case body = "Body"
        case cookies = "Cookies"
        case timing = "Timing"
        case raw = "Raw"
        case ws = "WS"

        var id: String { rawValue }
    }

    enum BodyDisplayMode: String, CaseIterable, Identifiable {
        case pretty = "Pretty"
        case tree = "Tree"
        case raw = "Raw"
        case hex = "Hex"

        var id: String { rawValue }
    }

    @State private var selectedTab: Tab = .overview
    @State private var showResponseSide: Bool = true
    @State private var bodyMode: BodyDisplayMode = .pretty

    private var visibleTabs: [Tab] {
        var base: [Tab] = [.overview, .headers, .body, .cookies, .timing, .raw]
        if flow.state == .websocket || !flow.webSocketFrames.isEmpty {
            base.append(.ws)
        }
        return base
    }

    var body: some View {
        VStack(spacing: 0) {
            // Compact summary header
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    MethodBadge(method: flow.method)
                    StatusBadge(code: flow.statusCode, state: flow.state)
                    Spacer()
                    Text(flow.shortDurationLabel)
                        .font(.system(.caption, design: .monospaced).weight(.semibold))
                        .foregroundColor(WLTheme.textSecondary)
                    Text(ByteFormat.human(flow.responseSizeBytes))
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(WLTheme.textTertiary)
                }

                Text(flow.urlString)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(WLTheme.textPrimary)
                    .textSelection(.enabled)
                    .lineLimit(3)
            }
            .padding()
            .background(WLTheme.surface)
            .overlay(alignment: .bottom) { Divider() }

            // Inspector tab strip
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(visibleTabs) { tab in
                        Button {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                selectedTab = tab
                            }
                        } label: {
                            Text(tab.rawValue)
                                .font(.caption.weight(.semibold))
                                .foregroundColor(selectedTab == tab ? .white : WLTheme.textSecondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(
                                    selectedTab == tab ? AnyShapeStyle(WLTheme.accent) : AnyShapeStyle(WLTheme.surface),
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 10)
            }
            .background(WLTheme.canvas)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch selectedTab {
                    case .overview: overviewTab
                    case .headers: headersTab
                    case .body: bodyTab
                    case .cookies: cookiesTab
                    case .timing: timingTab
                    case .raw: rawTab
                    case .ws: WebSocketInspectorView(frames: flow.webSocketFrames)
                    }
                }
                .padding()
            }
            .background(WLTheme.canvas)
        }
        .navigationTitle(flow.host)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button {
                        appState.sendToRepeater(flow)
                    } label: {
                        Label("Send to Repeater", systemImage: "repeat")
                    }
                    Button {
                        appState.sendToComposer(flow)
                    } label: {
                        Label("Open in API Client", systemImage: "paperplane")
                    }
                    Button {
                        appState.sendToComparer(flow, slot: 0)
                    } label: {
                        Label("Compare as Item A", systemImage: "arrow.left.square")
                    }
                    Button {
                        appState.sendToComparer(flow, slot: 1)
                    } label: {
                        Label("Compare as Item B", systemImage: "arrow.right.square")
                    }
                    Divider()
                    Button {
                        UIPasteboard.general.string = CurlCodec.exportCurl(flow: flow)
                        appState.showToast("Copied as cURL")
                    } label: {
                        Label("Copy as cURL", systemImage: "terminal")
                    }
                    Button {
                        appState.togglePin(flowID: flow.id)
                    } label: {
                        Label(flow.isPinned ? "Unpin" : "Pin Request", systemImage: flow.isPinned ? "pin.slash" : "pin")
                    }
                } label: {
                    Image(systemName: "square.and.arrow.up.circle")
                }
            }
        }
    }

    // MARK: - Overview

    private var overviewTab: some View {
        VStack(spacing: 12) {
            WLCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text("GENERAL")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(WLTheme.textTertiary)
                    overviewRow("URL", flow.urlString)
                    overviewRow("Method", flow.method)
                    overviewRow("Status", flow.statusCode.map { "\($0) \(flow.statusMessage)" } ?? flow.state.rawValue)
                    overviewRow("Protocol", flow.httpVersion)
                    overviewRow("TLS", flow.isTLS ? (flow.isDecrypted ? "HTTPS (Decrypted)" : "HTTPS (Passthrough)") : "Plain HTTP")
                    overviewRow("Client", flow.clientAddress)
                    overviewRow("Content-Type", flow.contentType.isEmpty ? "—" : flow.contentType)
                    overviewRow("Request Size", ByteFormat.human(flow.requestSizeBytes))
                    overviewRow("Response Size", ByteFormat.human(flow.responseSizeBytes))
                    overviewRow("Timestamp", DateFormatter.localizedString(from: flow.timestamp, dateStyle: .short, timeStyle: .medium))
                    if let err = flow.errorMessage, !err.isEmpty {
                        overviewRow("Error", err, color: WLTheme.rose)
                    }
                }
            }

            if !flow.queryItems.isEmpty {
                WLCard {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("QUERY PARAMETERS (\(flow.queryItems.count))")
                            .font(.caption2.weight(.bold))
                            .foregroundColor(WLTheme.textTertiary)
                        ForEach(flow.queryItems) { item in
                            KeyValueRow(key: item.name, value: item.value)
                        }
                    }
                }
            }
        }
    }

    private func overviewRow(_ label: String, _ value: String, color: Color = WLTheme.textPrimary) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundColor(WLTheme.textSecondary)
                .frame(width: 96, alignment: .leading)
            Text(value)
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(color)
                .textSelection(.enabled)
            Spacer(minLength: 0)
        }
    }

    // MARK: - Headers

    private var headersTab: some View {
        VStack(spacing: 12) {
            WLCard {
                VStack(alignment: .leading, spacing: 6) {
                    Text("REQUEST HEADERS (\(flow.requestHeaders.count))")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(WLTheme.textTertiary)
                    if flow.requestHeaders.isEmpty {
                        Text("No request headers")
                            .font(.caption)
                            .foregroundColor(WLTheme.textTertiary)
                    } else {
                        ForEach(flow.requestHeaders) { h in
                            KeyValueRow(key: h.name, value: h.value)
                            Divider().opacity(0.4)
                        }
                    }
                }
            }

            WLCard {
                VStack(alignment: .leading, spacing: 6) {
                    Text("RESPONSE HEADERS (\(flow.responseHeaders.count))")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(WLTheme.textTertiary)
                    if flow.responseHeaders.isEmpty {
                        Text("No response headers")
                            .font(.caption)
                            .foregroundColor(WLTheme.textTertiary)
                    } else {
                        ForEach(flow.responseHeaders) { h in
                            KeyValueRow(key: h.name, value: h.value)
                            Divider().opacity(0.4)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Body

    private var bodyTab: some View {
        let data = showResponseSide ? flow.responseBody : flow.requestBody
        let ct = showResponseSide
            ? flow.contentType
            : (flow.requestHeaders.first(where: { $0.name.lowercased() == "content-type" })?.value ?? "")
        let rawText = showResponseSide ? flow.responseBodyString : flow.requestBodyString

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Picker("Side", selection: $showResponseSide) {
                    Text("Response").tag(true)
                    Text("Request").tag(false)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 200)

                Spacer()

                Button {
                    UIPasteboard.general.string = rawText
                    appState.showToast("Copied body")
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.caption)
                        .padding(8)
                        .background(WLTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)

                Button {
                    appState.sendToDecoder(rawText)
                } label: {
                    Image(systemName: "character.cursor.ibeam")
                        .font(.caption)
                        .padding(8)
                        .background(WLTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }

            Picker("Format", selection: $bodyMode) {
                ForEach(BodyDisplayMode.allCases) { m in
                    Text(m.rawValue).tag(m)
                }
            }
            .pickerStyle(.segmented)

            if data.isEmpty {
                WLCard {
                    Text("No body payload (\(showResponseSide ? "Response" : "Request") is empty)")
                        .font(.caption)
                        .foregroundColor(WLTheme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 20)
                }
            } else {
                switch bodyMode {
                case .pretty:
                    let pretty = JSONTreeBuilder.prettyPrint(data: data, contentType: ct)
                    ScrollView(.horizontal, showsIndicators: true) {
                        Text(SyntaxHighlighter.highlight(pretty, contentType: ct, isDark: colorScheme == .dark))
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                            .padding(12)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(WLTheme.border, lineWidth: 1))

                case .tree:
                    if let tree = JSONTreeBuilder.build(from: data) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            JSONTreeView(node: tree)
                                .frame(minWidth: 300, alignment: .leading)
                        }
                    } else {
                        WLCard {
                            Text("Payload is not valid JSON — switch to Pretty or Raw view.")
                                .font(.caption)
                                .foregroundColor(WLTheme.textSecondary)
                        }
                    }

                case .raw:
                    ScrollView(.horizontal, showsIndicators: true) {
                        Text(rawText)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(WLTheme.textPrimary)
                            .textSelection(.enabled)
                            .padding(12)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 12))

                case .hex:
                    ScrollView(.horizontal, showsIndicators: true) {
                        Text(JSONTreeBuilder.hexDump(data))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(WLTheme.textPrimary)
                            .textSelection(.enabled)
                            .padding(12)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }

    // MARK: - Cookies

    private var cookiesTab: some View {
        VStack(spacing: 12) {
            WLCard {
                VStack(alignment: .leading, spacing: 6) {
                    Text("REQUEST COOKIES (\(flow.requestCookies.count))")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(WLTheme.textTertiary)
                    if flow.requestCookies.isEmpty {
                        Text("No Cookie header sent")
                            .font(.caption)
                            .foregroundColor(WLTheme.textTertiary)
                    } else {
                        ForEach(flow.requestCookies) { c in
                            KeyValueRow(key: c.name, value: c.value)
                        }
                    }
                }
            }

            WLCard {
                VStack(alignment: .leading, spacing: 6) {
                    Text("RESPONSE SET-COOKIE (\(flow.responseCookies.count))")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(WLTheme.textTertiary)
                    if flow.responseCookies.isEmpty {
                        Text("No Set-Cookie headers returned")
                            .font(.caption)
                            .foregroundColor(WLTheme.textTertiary)
                    } else {
                        ForEach(flow.responseCookies) { c in
                            KeyValueRow(key: c.name, value: c.value)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Timing Waterfall

    private var timingTab: some View {
        let t = flow.timing
        let total = max(1, t.totalMs)
        let phases: [(String, Double, Double, Color)] = [
            ("DNS Lookup", 0, t.dnsMs, WLTheme.teal),
            ("TCP Connect", t.dnsMs, t.connectMs, WLTheme.sky),
            ("TLS Handshake", t.dnsMs + t.connectMs, t.tlsMs, WLTheme.violet),
            ("Request Send", t.dnsMs + t.connectMs + t.tlsMs, t.sendMs, WLTheme.orange),
            ("Waiting (TTFB)", t.dnsMs + t.connectMs + t.tlsMs + t.sendMs, t.waitMs, WLTheme.emerald),
            ("Content Download", t.dnsMs + t.connectMs + t.tlsMs + t.sendMs + t.waitMs, t.receiveMs, WLTheme.amber)
        ]

        return WLCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("TIMING WATERFALL")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(WLTheme.textTertiary)
                    Spacer()
                    Text(String(format: "Total: %.1f ms", t.totalMs))
                        .font(.system(.caption, design: .monospaced).weight(.bold))
                        .foregroundColor(WLTheme.accent)
                }

                ForEach(phases, id: \.0) { label, start, duration, color in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(label)
                                .font(.caption)
                                .foregroundColor(WLTheme.textSecondary)
                            Spacer()
                            Text(String(format: "%.1f ms", duration))
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundColor(WLTheme.textPrimary)
                        }
                        GeometryReader { geo in
                            let x = (start / total) * geo.size.width
                            let w = max(duration > 0 ? 4 : 0, (duration / total) * geo.size.width)
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(WLTheme.codeBackground)
                                    .frame(height: 8)
                                Capsule()
                                    .fill(color)
                                    .frame(width: min(geo.size.width - x, w), height: 8)
                                    .offset(x: min(geo.size.width, x))
                            }
                        }
                        .frame(height: 8)
                    }
                }
            }
        }
    }

    // MARK: - Raw

    private var rawTab: some View {
        VStack(spacing: 12) {
            WLCard {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("RAW REQUEST")
                            .font(.caption2.weight(.bold))
                            .foregroundColor(WLTheme.textTertiary)
                        Spacer()
                        Button("Copy") {
                            UIPasteboard.general.string = flow.rawRequestString
                            appState.showToast("Copied raw request")
                        }
                        .font(.caption.weight(.semibold))
                    }
                    ScrollView(.horizontal) {
                        Text(SyntaxHighlighter.highlight(flow.rawRequestString, contentType: "http", isDark: colorScheme == .dark))
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                    }
                }
            }

            WLCard {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("RAW RESPONSE")
                            .font(.caption2.weight(.bold))
                            .foregroundColor(WLTheme.textTertiary)
                        Spacer()
                        Button("Copy") {
                            UIPasteboard.general.string = flow.rawResponseString
                            appState.showToast("Copied raw response")
                        }
                        .font(.caption.weight(.semibold))
                    }
                    ScrollView(.horizontal) {
                        Text(SyntaxHighlighter.highlight(flow.rawResponseString, contentType: "http", isDark: colorScheme == .dark))
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                    }
                }
            }
        }
    }
}
