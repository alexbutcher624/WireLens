import Charts
import SwiftUI

struct StatisticsView: View {
    @EnvironmentObject var appState: AppState

    private var statusBuckets: [(label: String, count: Int, color: Color)] {
        let flows = appState.flows
        let c2 = flows.filter { (200..<300).contains($0.statusCode ?? 0) }.count
        let c3 = flows.filter { (300..<400).contains($0.statusCode ?? 0) }.count
        let c4 = flows.filter { (400..<500).contains($0.statusCode ?? 0) }.count
        let c5 = flows.filter { (500..<600).contains($0.statusCode ?? 0) }.count
        let cOther = flows.filter { $0.state == .websocket || $0.statusCode == nil }.count
        let all: [(label: String, count: Int, color: Color)] = [
            ("2xx", c2, WLTheme.emerald),
            ("3xx", c3, WLTheme.sky),
            ("4xx", c4, WLTheme.amber),
            ("5xx", c5, WLTheme.rose),
            ("WS/Other", cOther, WLTheme.violet)
        ]
        return all.filter { $0.count > 0 }
    }

    private var topHosts: [(host: String, count: Int)] {
        let counts = Dictionary(grouping: appState.flows, by: { $0.host }).mapValues { $0.count }
        return counts.sorted { $0.value > $1.value }.prefix(6).map { ($0.key, $0.value) }
    }

    private var avgLatencyMs: Double {
        let valid = appState.flows.map(\.timing.totalMs).filter { $0 > 0 }
        guard !valid.isEmpty else { return 0 }
        return valid.reduce(0, +) / Double(valid.count)
    }

    private var totalBytes: Int {
        appState.flows.reduce(0) { $0 + $1.requestSizeBytes + $1.responseSizeBytes }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Summary KPI Grid
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    kpiCard("Total Requests", "\(appState.flows.count)", "waveform.path.ecg", WLTheme.accent)
                    kpiCard("Unique Hosts", "\(Set(appState.flows.map(\.host)).count)", "globe", WLTheme.emerald)
                    kpiCard("Avg Latency", String(format: "%.0f ms", avgLatencyMs), "gauge.with.dots.needle.33percent", WLTheme.amber)
                    kpiCard("Data Transfer", ByteFormat.human(totalBytes), "arrow.up.arrow.down", WLTheme.violet)
                }

                if !statusBuckets.isEmpty {
                    WLCard {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("STATUS DISTRIBUTION")
                                .font(.caption2.weight(.bold))
                                .foregroundColor(WLTheme.textTertiary)
                            Chart(statusBuckets, id: \.label) { bucket in
                                BarMark(
                                    x: .value("Status", bucket.label),
                                    y: .value("Count", bucket.count)
                                )
                                .foregroundStyle(bucket.color)
                                .cornerRadius(6)
                            }
                            .frame(height: 180)
                        }
                    }
                }

                if !topHosts.isEmpty {
                    WLCard {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("TOP HOSTS")
                                .font(.caption2.weight(.bold))
                                .foregroundColor(WLTheme.textTertiary)
                            Chart(topHosts, id: \.host) { item in
                                BarMark(
                                    x: .value("Requests", item.count),
                                    y: .value("Host", item.host)
                                )
                                .foregroundStyle(WLTheme.brandGradient)
                                .cornerRadius(6)
                            }
                            .frame(height: max(140, CGFloat(topHosts.count) * 34))
                        }
                    }
                }
            }
            .padding()
        }
        .background(WLTheme.canvas)
        .navigationTitle("Statistics")
    }

    private func kpiCard(_ title: String, _ value: String, _ icon: String, _ color: Color) -> some View {
        WLCard(padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(color)
                Text(value)
                    .font(.title2.weight(.bold).monospacedDigit())
                    .foregroundColor(WLTheme.textPrimary)
                Text(title)
                    .font(.caption)
                    .foregroundColor(WLTheme.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
