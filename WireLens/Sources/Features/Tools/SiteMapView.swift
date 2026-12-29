import SwiftUI

struct SiteMapView: View {
    @EnvironmentObject var appState: AppState

    private var hostGroups: [(host: String, paths: [(path: String, flows: [CapturedFlow])])] {
        let byHost = Dictionary(grouping: appState.flows, by: { $0.host })
        return byHost.keys.sorted().map { host in
            let flows = byHost[host] ?? []
            let byPath = Dictionary(grouping: flows, by: { $0.path.isEmpty ? "/" : $0.path })
            let pathList = byPath.keys.sorted().map { ($0, byPath[$0] ?? []) }
            return (host, pathList)
        }
    }

    var body: some View {
        List {
            if hostGroups.isEmpty {
                WLEmptyState(
                    icon: "network",
                    title: "Site Map Empty",
                    message: "Capture traffic or load a sample session to explore the hierarchical host and endpoint tree.",
                    primaryTitle: "Load Sample Session",
                    primaryAction: { appState.loadSampleSession() }
                )
                .listRowBackground(Color.clear)
            } else {
                ForEach(hostGroups, id: \.host) { group in
                    Section {
                        ForEach(group.paths, id: \.path) { item in
                            if let latest = item.flows.first {
                                NavigationLink(destination: FlowInspectorView(flow: latest)) {
                                    HStack(spacing: 8) {
                                        Image(systemName: "doc.text")
                                            .font(.caption)
                                            .foregroundColor(WLTheme.accent)
                                        Text(item.path)
                                            .font(.system(.caption, design: .monospaced))
                                            .foregroundColor(WLTheme.textPrimary)
                                            .lineLimit(1)
                                        Spacer()
                                        Text("\(item.flows.count)")
                                            .font(.caption2.monospacedDigit())
                                            .foregroundColor(WLTheme.textTertiary)
                                        StatusBadge(code: latest.statusCode, state: latest.state)
                                    }
                                }
                                .listRowBackground(WLTheme.surface)
                            }
                        }
                    } header: {
                        HStack {
                            Image(systemName: "globe")
                                .foregroundColor(WLTheme.emerald)
                            Text(group.host)
                                .font(.caption.weight(.bold))
                            Spacer()
                            Text("\(group.paths.count) endpoints")
                                .font(.caption2)
                                .foregroundColor(WLTheme.textTertiary)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(WLTheme.canvas)
        .navigationTitle("Site Map")
    }
}
