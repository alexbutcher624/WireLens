import SwiftUI

struct ProxyLogView: View {
    @EnvironmentObject var proxyEngine: ProxyEngine
    @State private var selectedLevel: ProxyLogEntry.Level?

    private var filteredLogs: [ProxyLogEntry] {
        guard let lvl = selectedLevel else { return proxyEngine.logs }
        return proxyEngine.logs.filter { $0.level == lvl }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    filterPill("All", active: selectedLevel == nil, color: WLTheme.accent) { selectedLevel = nil }
                    filterPill("INFO", active: selectedLevel == .info, color: WLTheme.sky) { selectedLevel = .info }
                    filterPill("TLS", active: selectedLevel == .tls, color: WLTheme.emerald) { selectedLevel = .tls }
                    filterPill("RULE", active: selectedLevel == .rule, color: WLTheme.amber) { selectedLevel = .rule }
                    filterPill("ERR", active: selectedLevel == .error, color: WLTheme.rose) { selectedLevel = .error }
                }
                .padding()
            }

            if filteredLogs.isEmpty {
                WLEmptyState(
                    icon: "terminal",
                    title: "No Logs Yet",
                    message: "Start proxy capture to inspect real-time connections, TLS handshakes, rule matches, and errors."
                )
            } else {
                List(filteredLogs) { entry in
                    HStack(alignment: .top, spacing: 8) {
                        Text(entry.level.rawValue)
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundColor(color(entry.level))
                            .frame(width: 34, alignment: .leading)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.message)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(WLTheme.textPrimary)
                                .textSelection(.enabled)
                            Text(entry.timestamp, style: .time)
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundColor(WLTheme.textTertiary)
                        }
                    }
                    .listRowBackground(WLTheme.surface)
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            }
        }
        .background(WLTheme.canvas)
        .navigationTitle("Connection Log")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Clear") { proxyEngine.clearLogs() }
                    .foregroundColor(WLTheme.rose)
            }
        }
    }

    private func filterPill(_ title: String, active: Bool, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(.caption2, design: .monospaced).weight(.bold))
                .foregroundColor(active ? .white : color)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(active ? color : color.opacity(0.14), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func color(_ level: ProxyLogEntry.Level) -> Color {
        switch level {
        case .info: return WLTheme.sky
        case .tls: return WLTheme.emerald
        case .rule: return WLTheme.amber
        case .error: return WLTheme.rose
        }
    }
}
