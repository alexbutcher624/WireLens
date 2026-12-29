import SwiftUI

struct FlowRowView: View {
    let flow: CapturedFlow

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                MethodBadge(method: flow.method)

                Text(flow.path.isEmpty ? "/" : flow.path)
                    .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                    .foregroundColor(WLTheme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Spacer()

                StatusBadge(code: flow.statusCode, state: flow.state)
            }

            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    Image(systemName: flow.isTLS ? (flow.isDecrypted ? "lock.open.fill" : "lock.fill") : "globe")
                        .font(.system(size: 10))
                        .foregroundColor(flow.isTLS ? (flow.isDecrypted ? WLTheme.emerald : WLTheme.textTertiary) : WLTheme.amber)
                    Text(flow.host)
                        .font(.caption)
                        .foregroundColor(WLTheme.textSecondary)
                        .lineLimit(1)
                }

                if flow.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 9))
                        .foregroundColor(WLTheme.amber)
                }
                if flow.isRewritten {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 9))
                        .foregroundColor(WLTheme.sky)
                }
                if flow.isScripted {
                    Image(systemName: "curlybraces")
                        .font(.system(size: 9))
                        .foregroundColor(WLTheme.violet)
                }
                if !flow.webSocketFrames.isEmpty {
                    Text("\(flow.webSocketFrames.count) frames")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundColor(WLTheme.violet)
                }

                Spacer()

                Text(ByteFormat.human(flow.responseSizeBytes))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(WLTheme.textTertiary)

                Text(flow.shortDurationLabel)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundColor(WLTheme.textSecondary)
                    .frame(minWidth: 46, alignment: .trailing)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}
