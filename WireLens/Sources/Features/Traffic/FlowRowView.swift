import SwiftUI

struct FlowRowView: View {
    let flow: CapturedFlow

    private var accentColor: Color {
        if let hex = flow.tagColorHex, let val = UInt32(hex, radix: 16) {
            return Color(hex: val)
        }
        return WLTheme.statusColor(code: flow.statusCode, state: flow.state)
    }

    var body: some View {
        HStack(spacing: 10) {
            // Signature color-coded HTTP status rail
            RoundedRectangle(cornerRadius: 2)
                .fill(accentColor)
                .frame(width: 3.5)
                .padding(.vertical, 2)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 7) {
                    MethodBadge(method: flow.method)

                    Text(flow.path.isEmpty ? "/" : flow.path)
                        .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                        .foregroundColor(WLTheme.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer(minLength: 4)

                    StatusBadge(code: flow.statusCode, state: flow.state)
                }

                HStack(spacing: 7) {
                    Image(systemName: flow.isTLS ? (flow.isDecrypted ? "lock.open.fill" : "lock.fill") : "globe")
                        .font(.system(size: 9))
                        .foregroundColor(flow.isTLS ? (flow.isDecrypted ? WLTheme.emerald : WLTheme.textTertiary) : WLTheme.amber)

                    Text(flow.host)
                        .font(.caption.weight(.medium))
                        .foregroundColor(WLTheme.textSecondary)
                        .lineLimit(1)

                    if flow.isPinned {
                        Image(systemName: "pin.fill").font(.system(size: 9)).foregroundColor(WLTheme.amber)
                    }
                    if flow.isRewritten {
                        Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 9)).foregroundColor(WLTheme.sky)
                    }
                    if flow.isScripted {
                        Image(systemName: "curlybraces").font(.system(size: 9)).foregroundColor(WLTheme.violet)
                    }
                    if !flow.note.isEmpty {
                        Image(systemName: "text.bubble.fill").font(.system(size: 9)).foregroundColor(WLTheme.teal)
                    }
                    if !flow.webSocketFrames.isEmpty {
                        Text("\(flow.webSocketFrames.count) WS")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundColor(WLTheme.violet)
                    }

                    Spacer()

                    Text(ByteFormat.human(flow.responseSizeBytes))
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(WLTheme.textTertiary)

                    Text(flow.shortDurationLabel)
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundColor(WLTheme.textSecondary)
                        .frame(minWidth: 44, alignment: .trailing)
                }
            }
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
    }
}
