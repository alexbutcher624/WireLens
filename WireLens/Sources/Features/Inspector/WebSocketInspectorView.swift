import SwiftUI

struct WebSocketInspectorView: View {
    let frames: [WebSocketFrame]
    @Environment(\.colorScheme) var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if frames.isEmpty {
                WLEmptyState(
                    icon: "arrow.left.arrow.right",
                    title: "No WebSocket Frames",
                    message: "Frames will appear here in real time once messages are exchanged on this connection."
                )
            } else {
                ForEach(frames) { frame in
                    WLCard(padding: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                HStack(spacing: 4) {
                                    Image(systemName: frame.direction == .outgoing ? "arrow.up.right" : "arrow.down.left")
                                    Text(frame.direction.rawValue)
                                }
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundColor(frame.direction == .outgoing ? WLTheme.sky : WLTheme.emerald)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background((frame.direction == .outgoing ? WLTheme.sky : WLTheme.emerald).opacity(0.14), in: RoundedRectangle(cornerRadius: 5))

                                Text(frame.opcode.rawValue)
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundColor(WLTheme.violet)

                                Spacer()

                                Text("\(frame.payloadSize) B")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundColor(WLTheme.textTertiary)

                                Text(frame.timestamp, style: .time)
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundColor(WLTheme.textTertiary)
                            }

                            if !frame.payloadText.isEmpty {
                                let formatted = JSONTreeBuilder.prettyPrint(data: Data(frame.payloadText.utf8), contentType: "application/json")
                                Text(SyntaxHighlighter.highlight(formatted, contentType: "json", isDark: colorScheme == .dark))
                                    .font(.system(.caption, design: .monospaced))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(8)
                                    .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
                            }
                        }
                    }
                }
            }
        }
    }
}
