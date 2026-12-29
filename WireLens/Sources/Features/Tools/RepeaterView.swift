import SwiftUI

struct RepeaterView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.colorScheme) var colorScheme

    @State private var isSending = false
    @State private var history: [CapturedFlow] = []
    @State private var selectedHistoryID: UUID?

    private var selectedResponse: CapturedFlow? {
        if let id = selectedHistoryID {
            return history.first(where: { $0.id == id })
        }
        return history.first
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                WLCard {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Menu {
                                ForEach(["GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "OPTIONS"], id: \.self) { m in
                                    Button(m) { appState.repeaterDraft.method = m }
                                }
                            } label: {
                                MethodBadge(method: appState.repeaterDraft.method)
                            }
                            TextField("URL", text: $appState.repeaterDraft.url)
                                .font(.system(.caption, design: .monospaced))
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }

                        Text("HEADERS")
                            .font(.caption2.weight(.bold))
                            .foregroundColor(WLTheme.textTertiary)
                        HeaderListEditor(items: $appState.repeaterDraft.headers)

                        if !["GET", "HEAD"].contains(appState.repeaterDraft.method.uppercased()) {
                            Text("BODY")
                                .font(.caption2.weight(.bold))
                                .foregroundColor(WLTheme.textTertiary)
                            TextEditor(text: $appState.repeaterDraft.bodyText)
                                .font(.system(.caption, design: .monospaced))
                                .frame(minHeight: 110)
                                .padding(6)
                                .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }

                        Button {
                            Task {
                                isSending = true
                                let res = await appState.executeDraft(appState.repeaterDraft, logToTraffic: true)
                                history.insert(res, at: 0)
                                selectedHistoryID = res.id
                                isSending = false
                            }
                        } label: {
                            HStack {
                                if isSending { ProgressView().tint(.white).scaleEffect(0.8) }
                                Image(systemName: "repeat")
                                Text(isSending ? "Sending…" : "Send")
                                    .fontWeight(.bold)
                            }
                            .font(.subheadline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(WLTheme.brandGradient, in: RoundedRectangle(cornerRadius: 10))
                        }
                        .disabled(isSending)
                    }
                }

                if !history.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(history.enumerated()), id: \.element.id) { idx, item in
                                Button {
                                    selectedHistoryID = item.id
                                } label: {
                                    HStack(spacing: 4) {
                                        Text("#\(history.count - idx)")
                                            .font(.system(.caption2, design: .monospaced).weight(.bold))
                                        Text("\(item.statusCode ?? 0)")
                                            .font(.system(.caption2, design: .monospaced))
                                    }
                                    .foregroundColor(selectedResponse?.id == item.id ? .white : WLTheme.statusColor(code: item.statusCode, state: item.state))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(
                                        selectedResponse?.id == item.id
                                            ? WLTheme.accent
                                            : WLTheme.surface,
                                        in: Capsule()
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                if let res = selectedResponse {
                    WLCard {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                StatusBadge(code: res.statusCode, state: res.state)
                                Text(res.shortDurationLabel)
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundColor(WLTheme.textSecondary)
                                Text(ByteFormat.human(res.responseSizeBytes))
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundColor(WLTheme.textTertiary)
                                Spacer()
                                Button("Diff A/B") {
                                    appState.sendToComparer(res, slot: history.count > 1 ? 1 : 0)
                                }
                                .font(.caption.weight(.semibold))
                                NavigationLink(destination: FlowInspectorView(flow: res)) {
                                    Text("Inspect")
                                        .font(.caption.weight(.semibold))
                                }
                            }
                            let pretty = JSONTreeBuilder.prettyPrint(data: res.responseBody, contentType: res.contentType)
                            ScrollView(.horizontal) {
                                Text(SyntaxHighlighter.highlight(pretty, contentType: res.contentType, isDark: colorScheme == .dark))
                                    .font(.system(.caption, design: .monospaced))
                                    .textSelection(.enabled)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
            }
            .padding()
        }
        .background(WLTheme.canvas)
        .navigationTitle("Repeater")
    }
}
