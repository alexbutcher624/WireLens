import SwiftUI
import UIKit
import WebKit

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
        case code = "Code"
        case raw = "Raw"
        case ws = "WS"

        var id: String { rawValue }
    }

    enum BodyDisplayMode: String, CaseIterable, Identifiable {
        case pretty = "Pretty"
        case tree = "Tree"
        case preview = "Preview"
        case raw = "Raw"
        case hex = "Hex"
        case aes = "AES"

        var id: String { rawValue }
    }

    @State private var selectedTab: Tab = .overview
    @State private var showResponseSide: Bool = true
    @State private var bodyMode: BodyDisplayMode = .pretty
    @State private var headersAsText: Bool = false
    @State private var bodySearch: String = ""
    @State private var jsonPathQuery: String = "$"
    @State private var selectedCodeLang: CodeGenerator.Language = .curl
    @State private var noteDraft: String = ""
    @State private var tagHex: String?
    @State private var aesKey: String = ""
    @State private var aesIV: String = ""
    @State private var aesMode: AESCryptoHelper.Mode = .cbc
    @State private var aesOutput: String = ""

    private let tagColors: [(name: String, hex: String)] = [
        ("Cyan", "38BDF8"), ("Emerald", "10B981"), ("Amber", "F59E0B"),
        ("Rose", "F43F5E"), ("Violet", "A78BFA"), ("Teal", "2DD4BF")
    ]

    private var visibleTabs: [Tab] {
        var base: [Tab] = [.overview, .headers, .body, .cookies, .timing, .code, .raw]
        if flow.state == .websocket || !flow.webSocketFrames.isEmpty {
            base.append(.ws)
        }
        return base
    }

    var body: some View {
        VStack(spacing: 0) {
            // Compact pinned summary header
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    MethodBadge(method: flow.method)
                    StatusBadge(code: flow.statusCode, state: flow.state)
                    if !flow.sourceApp.isEmpty {
                        Text(flow.sourceApp)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(WLTheme.accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(WLTheme.accent.opacity(0.12), in: Capsule())
                    }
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
                            withAnimation(.easeInOut(duration: 0.14)) {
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
                    case .code: codeTab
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
        .onAppear {
            noteDraft = flow.note
            tagHex = flow.tagColorHex
        }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button { appState.sendToRepeater(flow) } label: { Label("Send to Repeater", systemImage: "repeat") }
                    Button { appState.sendToComposer(flow) } label: { Label("Open in API Client", systemImage: "paperplane") }
                    Button { appState.sendToComparer(flow, slot: 0) } label: { Label("Compare as Item A", systemImage: "arrow.left.square") }
                    Button { appState.sendToComparer(flow, slot: 1) } label: { Label("Compare as Item B", systemImage: "arrow.right.square") }
                    Divider()
                    Button { appState.quickMock(from: flow) } label: { Label("Create Map Local Mock", systemImage: "doc.badge.gearshape") }
                    Button { appState.quickBreakpoint(from: flow) } label: { Label("Add Breakpoint", systemImage: "pause.circle") }
                    Button(role: .destructive) { appState.quickBlock(host: flow.host) } label: { Label("Block \(flow.host)", systemImage: "hand.raised") }
                    Divider()
                    Button {
                        UIPasteboard.general.string = CurlCodec.exportCurl(flow: flow)
                        appState.showToast("Copied as cURL")
                    } label: { Label("Copy as cURL", systemImage: "terminal") }
                    Button { appState.togglePin(flowID: flow.id) } label: {
                        Label(flow.isPinned ? "Unpin" : "Pin Request", systemImage: flow.isPinned ? "pin.slash" : "pin")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
    }

    // MARK: - Overview

    private var overviewTab: some View {
        VStack(spacing: 12) {
            // Quick action strip
            HStack(spacing: 8) {
                quickAction("Repeat", icon: "repeat", color: WLTheme.accent) { appState.sendToRepeater(flow) }
                quickAction("Mock", icon: "doc.badge.gearshape", color: WLTheme.teal) { appState.quickMock(from: flow) }
                quickAction("Break", icon: "pause.circle", color: WLTheme.orange) { appState.quickBreakpoint(from: flow) }
                quickAction("Block", icon: "hand.raised", color: WLTheme.rose) { appState.quickBlock(host: flow.host) }
            }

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
                    overviewRow("Content-Type", flow.contentType.isEmpty ? "—" : flow.contentType)
                    overviewRow("Request Size", ByteFormat.human(flow.requestSizeBytes))
                    overviewRow("Response Size", ByteFormat.human(flow.responseSizeBytes))
                    overviewRow("Timestamp", DateFormatter.localizedString(from: flow.timestamp, dateStyle: .short, timeStyle: .medium))
                    if let err = flow.errorMessage, !err.isEmpty {
                        overviewRow("Error", err, color: WLTheme.rose)
                    }
                }
            }

            // Color tag & comment (Proxyman style!)
            WLCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text("TAG & COMMENT")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(WLTheme.textTertiary)

                    HStack(spacing: 10) {
                        Button {
                            tagHex = nil
                        } label: {
                            Circle()
                                .stroke(tagHex == nil ? WLTheme.textPrimary : WLTheme.border, lineWidth: 2)
                                .frame(width: 24, height: 24)
                                .overlay(Image(systemName: "xmark").font(.system(size: 10)).foregroundColor(WLTheme.textTertiary))
                        }
                        ForEach(tagColors, id: \.hex) { item in
                            Button {
                                tagHex = item.hex
                            } label: {
                                Circle()
                                    .fill(Color(hex: UInt32(item.hex, radix: 16) ?? 0x38BDF8))
                                    .frame(width: 24, height: 24)
                                    .overlay(
                                        Circle().stroke(Color.white, lineWidth: tagHex == item.hex ? 2.5 : 0)
                                    )
                            }
                        }
                        Spacer()
                        Button("Save") {
                            appState.updateFlowNoteAndTag(flowID: flow.id, note: noteDraft, tagHex: tagHex)
                        }
                        .font(.caption.weight(.bold))
                        .foregroundColor(WLTheme.accent)
                    }

                    TextField("Add a debugging note…", text: $noteDraft)
                        .font(.caption)
                        .padding(9)
                        .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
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

    private func quickAction(_ title: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.subheadline.weight(.semibold))
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
            }
            .foregroundColor(color)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    private func overviewRow(_ label: String, _ value: String, color: Color = WLTheme.textPrimary) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundColor(WLTheme.textSecondary)
                .frame(width: 94, alignment: .leading)
            Text(value)
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(color)
                .textSelection(.enabled)
            Spacer(minLength: 0)
        }
    }

    // MARK: - Headers (Table + Text Toggle)

    private var headersTab: some View {
        VStack(spacing: 12) {
            Picker("Format", selection: $headersAsText) {
                Text("Table").tag(false)
                Text("Raw Text").tag(true)
            }
            .pickerStyle(.segmented)

            headersCard(title: "REQUEST HEADERS", headers: flow.requestHeaders)
            headersCard(title: "RESPONSE HEADERS", headers: flow.responseHeaders)
        }
    }

    private func headersCard(title: String, headers: [HTTPHeader]) -> some View {
        WLCard {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("\(title) (\(headers.count))")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(WLTheme.textTertiary)
                    Spacer()
                    Button("Copy All") {
                        UIPasteboard.general.string = headers.map { "\($0.name): \($0.value)" }.joined(separator: "\n")
                        appState.showToast("Copied headers")
                    }
                    .font(.caption2.weight(.semibold))
                }
                if headers.isEmpty {
                    Text("None").font(.caption).foregroundColor(WLTheme.textTertiary)
                } else if headersAsText {
                    let block = headers.map { "\($0.name): \($0.value)" }.joined(separator: "\n")
                    Text(SyntaxHighlighter.highlight(block, contentType: "http", isDark: colorScheme == .dark))
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
                } else {
                    ForEach(headers) { h in
                        KeyValueRow(key: h.name, value: h.value)
                        Divider().opacity(0.35)
                    }
                }
            }
        }
    }

    // MARK: - Body (Pretty, Tree + JSONPath, Preview, Raw, Hex, AES)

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
                .frame(maxWidth: 190)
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
                Button {
                    appState.sendToDecoder(rawText)
                } label: {
                    Image(systemName: "character.cursor.ibeam")
                        .font(.caption)
                        .padding(8)
                        .background(WLTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(BodyDisplayMode.allCases) { m in
                        Button(m.rawValue) { bodyMode = m }
                            .font(.caption2.weight(.bold))
                            .foregroundColor(bodyMode == m ? .white : WLTheme.textSecondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(bodyMode == m ? WLTheme.accent : WLTheme.surface, in: Capsule())
                            .buttonStyle(.plain)
                    }
                }
            }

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
                    HStack {
                        Image(systemName: "magnifyingglass").font(.caption).foregroundColor(WLTheme.textTertiary)
                        TextField("Filter lines in body…", text: $bodySearch)
                            .font(.system(.caption, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                    .padding(9)
                    .background(WLTheme.surface, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(WLTheme.border, lineWidth: 1))

                    let pretty = JSONTreeBuilder.prettyPrint(data: data, contentType: ct)
                    let display = bodySearch.isEmpty
                        ? pretty
                        : pretty.components(separatedBy: .newlines).filter { $0.localizedCaseInsensitiveContains(bodySearch) }.joined(separator: "\n")

                    ScrollView(.horizontal, showsIndicators: true) {
                        Text(SyntaxHighlighter.highlight(display.isEmpty ? "(No matching lines)" : display, contentType: ct, isDark: colorScheme == .dark))
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                            .padding(12)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(WLTheme.border, lineWidth: 1))

                case .tree:
                    // HTTPBot-style JSONPath Query Bar!
                    WLCard(padding: 10) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("JSONPATH QUERY (e.g. $.services[*].name)")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(WLTheme.textTertiary)
                            TextField("$.metrics.p95_ms", text: $jsonPathQuery)
                                .font(.system(.caption, design: .monospaced))
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(8)
                                .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
                            if jsonPathQuery != "$" && !jsonPathQuery.isEmpty {
                                Text(JSONPathEvaluator.evaluate(path: jsonPathQuery, in: data))
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundColor(WLTheme.emerald)
                                    .textSelection(.enabled)
                                    .padding(8)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
                            }
                        }
                    }

                    if let tree = JSONTreeBuilder.build(from: data) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            JSONTreeView(node: tree)
                                .frame(minWidth: 300, alignment: .leading)
                        }
                    } else {
                        WLCard {
                            Text("Payload is not valid JSON.")
                                .font(.caption)
                                .foregroundColor(WLTheme.textSecondary)
                        }
                    }

                case .preview:
                    if ct.lowercased().contains("image/"), let uiImage = UIImage(data: data) {
                        WLCard {
                            VStack(spacing: 8) {
                                Image(uiImage: uiImage)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(maxHeight: 360)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                Text("\(Int(uiImage.size.width)) × \(Int(uiImage.size.height)) px • \(ByteFormat.human(data.count))")
                                    .font(.system(.caption2, design: .monospaced))
                                    .foregroundColor(WLTheme.textSecondary)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    } else if ct.lowercased().contains("html") || rawText.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("<") {
                        HTMLPreviewWebView(html: rawText)
                            .frame(height: 380)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(WLTheme.border, lineWidth: 1))
                    } else {
                        WLCard {
                            Text("Visual preview is available for HTML and Image responses.")
                                .font(.caption)
                                .foregroundColor(WLTheme.textSecondary)
                        }
                    }

                case .raw:
                    ScrollView(.horizontal) {
                        Text(rawText)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(WLTheme.textPrimary)
                            .textSelection(.enabled)
                            .padding(12)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 12))

                case .hex:
                    ScrollView(.horizontal) {
                        Text(JSONTreeBuilder.hexDump(data))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(WLTheme.textPrimary)
                            .textSelection(.enabled)
                            .padding(12)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 12))

                case .aes:
                    WLCard {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("AES PAYLOAD DECRYPTOR")
                                .font(.caption2.weight(.bold))
                                .foregroundColor(WLTheme.textTertiary)
                            Picker("Mode", selection: $aesMode) {
                                ForEach(AESCryptoHelper.Mode.allCases) { m in Text(m.rawValue).tag(m) }
                            }
                            .pickerStyle(.segmented)
                            TextField("Secret Key (16/24/32 chars)", text: $aesKey)
                                .font(.system(.caption, design: .monospaced))
                                .textInputAutocapitalization(.never)
                                .padding(8)
                                .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
                            if aesMode == .cbc {
                                TextField("IV (16 chars)", text: $aesIV)
                                    .font(.system(.caption, design: .monospaced))
                                    .textInputAutocapitalization(.never)
                                    .padding(8)
                                    .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
                            }
                            Button("Decrypt Base64 Body") {
                                aesOutput = AESCryptoHelper.decryptBase64(cipherBase64: rawText, keyString: aesKey, ivString: aesIV, mode: aesMode)
                            }
                            .font(.caption.weight(.bold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(WLTheme.brandGradient, in: RoundedRectangle(cornerRadius: 8))
                            if !aesOutput.isEmpty {
                                Text(aesOutput)
                                    .font(.system(.caption, design: .monospaced))
                                    .textSelection(.enabled)
                                    .padding(8)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Code Generator

    private var codeTab: some View {
        let generated = CodeGenerator.generate(selectedCodeLang, flow: flow)
        return VStack(alignment: .leading, spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(CodeGenerator.Language.allCases) { lang in
                        Button(lang.rawValue) { selectedCodeLang = lang }
                            .font(.caption.weight(.semibold))
                            .foregroundColor(selectedCodeLang == lang ? .white : WLTheme.textSecondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(selectedCodeLang == lang ? WLTheme.accent : WLTheme.surface, in: Capsule())
                            .buttonStyle(.plain)
                    }
                }
            }

            WLCard {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(selectedCodeLang.rawValue.uppercased())
                            .font(.caption2.weight(.bold))
                            .foregroundColor(WLTheme.textTertiary)
                        Spacer()
                        Button {
                            UIPasteboard.general.string = generated
                            appState.showToast("Copied \(selectedCodeLang.rawValue) snippet")
                        } label: {
                            Label("Copy", systemImage: "doc.on.doc")
                                .font(.caption.weight(.semibold))
                        }
                    }
                    ScrollView(.horizontal) {
                        Text(generated)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(WLTheme.textPrimary)
                            .textSelection(.enabled)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 10))
                }
            }
        }
    }

    // MARK: - Cookies / Timing / Raw

    private var cookiesTab: some View {
        VStack(spacing: 12) {
            WLCard {
                VStack(alignment: .leading, spacing: 6) {
                    Text("REQUEST COOKIES (\(flow.requestCookies.count))")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(WLTheme.textTertiary)
                    if flow.requestCookies.isEmpty {
                        Text("No Cookie header sent").font(.caption).foregroundColor(WLTheme.textTertiary)
                    } else {
                        ForEach(flow.requestCookies) { c in KeyValueRow(key: c.name, value: c.value) }
                    }
                }
            }
            WLCard {
                VStack(alignment: .leading, spacing: 6) {
                    Text("RESPONSE SET-COOKIE (\(flow.responseCookies.count))")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(WLTheme.textTertiary)
                    if flow.responseCookies.isEmpty {
                        Text("No Set-Cookie headers returned").font(.caption).foregroundColor(WLTheme.textTertiary)
                    } else {
                        ForEach(flow.responseCookies) { c in KeyValueRow(key: c.name, value: c.value) }
                    }
                }
            }
        }
    }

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
                            Text(label).font(.caption).foregroundColor(WLTheme.textSecondary)
                            Spacer()
                            Text(String(format: "%.1f ms", duration))
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundColor(WLTheme.textPrimary)
                        }
                        GeometryReader { geo in
                            let x = (start / total) * geo.size.width
                            let w = max(duration > 0 ? 4 : 0, (duration / total) * geo.size.width)
                            ZStack(alignment: .leading) {
                                Capsule().fill(WLTheme.codeBackground).frame(height: 8)
                                Capsule().fill(color).frame(width: min(geo.size.width - x, w), height: 8).offset(x: min(geo.size.width, x))
                            }
                        }
                        .frame(height: 8)
                    }
                }
            }
        }
    }

    private var rawTab: some View {
        VStack(spacing: 12) {
            WLCard {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("RAW REQUEST").font(.caption2.weight(.bold)).foregroundColor(WLTheme.textTertiary)
                        Spacer()
                        Button("Copy") { UIPasteboard.general.string = flow.rawRequestString; appState.showToast("Copied raw request") }.font(.caption.weight(.semibold))
                    }
                    ScrollView(.horizontal) {
                        Text(SyntaxHighlighter.highlight(flow.rawRequestString, contentType: "http", isDark: colorScheme == .dark))
                            .font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                    }
                }
            }
            WLCard {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("RAW RESPONSE").font(.caption2.weight(.bold)).foregroundColor(WLTheme.textTertiary)
                        Spacer()
                        Button("Copy") { UIPasteboard.general.string = flow.rawResponseString; appState.showToast("Copied raw response") }.font(.caption.weight(.semibold))
                    }
                    ScrollView(.horizontal) {
                        Text(SyntaxHighlighter.highlight(flow.rawResponseString, contentType: "http", isDark: colorScheme == .dark))
                            .font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                    }
                }
            }
        }
    }
}

private struct HTMLPreviewWebView: UIViewRepresentable {
    let html: String

    func makeUIView(context: Context) -> WKWebView {
        let wv = WKWebView()
        wv.isOpaque = false
        wv.backgroundColor = .clear
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        uiView.loadHTMLString(html, baseURL: nil)
    }
}
