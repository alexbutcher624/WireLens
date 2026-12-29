import SwiftUI

struct ToolsHubView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 14)], spacing: 14) {
                    toolCard(
                        title: "Repeater",
                        subtitle: "Modify & resend captured requests",
                        icon: "repeat.circle.fill",
                        color: WLTheme.accent,
                        destination: RepeaterView()
                    )
                    toolCard(
                        title: "Batch Runner",
                        subtitle: "Parameterized QA request matrix",
                        icon: "square.stack.3d.up.fill",
                        color: WLTheme.orange,
                        destination: BatchRunnerView()
                    )
                    toolCard(
                        title: "Decoder",
                        subtitle: "Base64, URL, Hex, JWT & hashes",
                        icon: "character.cursor.ibeam",
                        color: WLTheme.violet,
                        destination: DecoderView()
                    )
                    toolCard(
                        title: "Comparer",
                        subtitle: "Line-by-line LCS request diff",
                        icon: "rectangle.split.2x1.fill",
                        color: WLTheme.teal,
                        destination: ComparerView()
                    )
                    toolCard(
                        title: "Site Map",
                        subtitle: "Hierarchical host & path tree",
                        icon: "network",
                        color: WLTheme.emerald,
                        destination: SiteMapView()
                    )
                    toolCard(
                        title: "Statistics",
                        subtitle: "Live charts & latency metrics",
                        icon: "chart.bar.xaxis",
                        color: WLTheme.sky,
                        destination: StatisticsView()
                    )
                }
                .padding()
            }
            .background(WLTheme.canvas)
            .navigationTitle("Tools")
        }
    }

    private func toolCard<Dest: View>(
        title: String,
        subtitle: String,
        icon: String,
        color: Color,
        destination: Dest
    ) -> some View {
        NavigationLink(destination: destination) {
            WLCard(padding: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(color.opacity(0.16))
                            .frame(width: 44, height: 44)
                        Image(systemName: icon)
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundColor(color)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title)
                            .font(.headline.weight(.bold))
                            .foregroundColor(WLTheme.textPrimary)
                        Text(subtitle)
                            .font(.caption)
                            .foregroundColor(WLTheme.textSecondary)
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
            }
        }
        .buttonStyle(.plain)
    }
}
