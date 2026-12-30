import SwiftUI

struct ToolsHubView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        NavigationStack(path: $appState.toolsPath) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    sectionLabel("BURP & DEBUGGER TOOLS")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 158), spacing: 12)], spacing: 12) {
                        toolTile("Repeater", "Modify & resend requests", "repeat.circle.fill", WLTheme.accent, .repeater)
                        toolTile("Batch Runner", "Parameterized QA tests", "square.stack.3d.up.fill", WLTheme.orange, .batchRunner)
                        toolTile("Decoder", "Base64, URL, Hex, JWT", "character.cursor.ibeam", WLTheme.violet, .decoder)
                        toolTile("Comparer", "Line-by-line diff", "rectangle.split.2x1.fill", WLTheme.teal, .comparer)
                        toolTile("Site Map", "Host & endpoint tree", "network", WLTheme.emerald, .siteMap)
                        toolTile("Statistics", "Charts & latency KPIs", "chart.bar.xaxis", WLTheme.sky, .statistics)
                        toolTile("WebSocket Lab", "Live WS client & frames", "arrow.left.arrow.right.circle.fill", WLTheme.violet, .wsTester)
                    }

                    sectionLabel("SETUP & DIAGNOSTICS")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 158), spacing: 12)], spacing: 12) {
                        toolTile("Root CA Wizard", "1-tap Safari profile install", "lock.shield.fill", WLTheme.emerald, .certGuide)
                        toolTile("QR Connect", "Pair other LAN devices", "qrcode", WLTheme.sky, .qrConnect)
                        toolTile("Connection Log", "Live proxy & TLS console", "terminal.fill", WLTheme.amber, .proxyLog)
                        toolTile("Settings", "Theme, lock, ports, SQLite", "gearshape.fill", WLTheme.textSecondary, .settings)
                    }
                }
                .padding()
            }
            .background(WLTheme.canvas)
            .navigationTitle("Tools")
            .navigationDestination(for: ToolRoute.self) { route in
                switch route {
                case .repeater: RepeaterView()
                case .batchRunner: BatchRunnerView()
                case .decoder: DecoderView()
                case .comparer: ComparerView()
                case .siteMap: SiteMapView()
                case .statistics: StatisticsView()
                case .wsTester: WebSocketTesterView()
                case .certGuide: CertificateGuideView()
                case .qrConnect: QRConnectView()
                case .proxyLog: ProxyLogView()
                case .settings: SettingsView()
                }
            }
        }
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title)
            .font(.caption2.weight(.bold))
            .foregroundColor(WLTheme.textTertiary)
            .padding(.leading, 4)
    }

    private func toolTile(_ title: String, _ subtitle: String, _ icon: String, _ color: Color, _ route: ToolRoute) -> some View {
        Button {
            Haptics.light()
            appState.toolsPath.append(route)
        } label: {
            WLCard(padding: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(color.opacity(0.16))
                            .frame(width: 40, height: 40)
                        Image(systemName: icon)
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundColor(color)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title)
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(WLTheme.textPrimary)
                        Text(subtitle)
                            .font(.caption2)
                            .foregroundColor(WLTheme.textSecondary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, minHeight: 114, alignment: .topLeading)
            }
        }
        .buttonStyle(.plain)
    }
}
