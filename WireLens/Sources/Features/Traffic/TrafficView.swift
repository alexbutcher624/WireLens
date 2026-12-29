import SwiftUI
import UniformTypeIdentifiers

struct TrafficView: View {
    @EnvironmentObject var appState: AppState
    @State private var showFilterSheet = false
    @State private var showHARImporter = false
    @State private var harExportURL: URL?
    @State private var showShareSheet = false

    private var groupedDomains: [(domain: String, flows: [CapturedFlow])] {
        let dict = Dictionary(grouping: appState.filteredFlows, by: { $0.host })
        return dict.keys.sorted().map { ($0, dict[$0] ?? []) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                TrafficCaptureBar()
                    .padding(.horizontal)
                    .padding(.top, 4)

                // Quick filter pills row
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        quickPill("All", isActive: !appState.filter.isActive) {
                            appState.filter.reset()
                        }
                        quickPill("Pinned", icon: "pin.fill", isActive: appState.filter.pinnedOnly) {
                            appState.filter.pinnedOnly.toggle()
                        }
                        quickPill("JSON", isActive: appState.filter.contentTypes.contains("json")) {
                            toggleContentType("json")
                        }
                        quickPill("Errors", isActive: appState.filter.statusCategories.contains(4) && appState.filter.statusCategories.contains(5)) {
                            if appState.filter.statusCategories.contains(4) && appState.filter.statusCategories.contains(5) {
                                appState.filter.statusCategories.remove(4)
                                appState.filter.statusCategories.remove(5)
                            } else {
                                appState.filter.statusCategories.insert(4)
                                appState.filter.statusCategories.insert(5)
                            }
                        }
                        quickPill("WebSocket", isActive: appState.filter.webSocketOnly) {
                            appState.filter.webSocketOnly.toggle()
                        }
                        quickPill(
                            appState.settings.groupByDomain ? "Grouped" : "Timeline",
                            icon: appState.settings.groupByDomain ? "folder.fill" : "list.bullet",
                            isActive: appState.settings.groupByDomain
                        ) {
                            appState.settings.groupByDomain.toggle()
                            appState.persistSettings()
                        }
                    }
                    .padding(.horizontal)
                }

                if appState.filteredFlows.isEmpty {
                    if appState.flows.isEmpty {
                        WLEmptyState(
                            icon: "waveform.path.ecg",
                            title: "Ready to Capture Traffic",
                            message: "Start the local proxy, trust the WireLens Root CA, or load a sample session to explore every inspector tool.",
                            primaryTitle: "Start Proxy Capture",
                            primaryAction: { appState.startCapture() },
                            secondaryTitle: "Load Sample Session",
                            secondaryAction: { appState.loadSampleSession() }
                        )
                    } else {
                        WLEmptyState(
                            icon: "line.3.horizontal.decrease.circle",
                            title: "No Matching Requests",
                            message: "Your current search or filter hid all \(appState.flows.count) captured requests.",
                            primaryTitle: "Clear Filters",
                            primaryAction: { appState.filter.reset() }
                        )
                    }
                } else {
                    List {
                        if appState.settings.groupByDomain {
                            ForEach(groupedDomains, id: \.domain) { group in
                                Section {
                                    ForEach(group.flows) { flow in
                                        flowNavigationRow(flow)
                                    }
                                } header: {
                                    HStack {
                                        Text(group.domain)
                                            .font(.caption.weight(.bold))
                                            .foregroundColor(WLTheme.textSecondary)
                                        Spacer()
                                        Text("\(group.flows.count)")
                                            .font(.caption2.monospacedDigit())
                                            .foregroundColor(WLTheme.textTertiary)
                                    }
                                }
                            }
                        } else {
                            ForEach(appState.filteredFlows) { flow in
                                flowNavigationRow(flow)
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                }
            }
            .background(WLTheme.canvas)
            .navigationTitle("Traffic")
            .searchable(text: $appState.filter.searchText, prompt: "Search URL, header, body…")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        showFilterSheet = true
                    } label: {
                        Image(systemName: appState.filter.isActive
                              ? "line.3.horizontal.decrease.circle.fill"
                              : "line.3.horizontal.decrease.circle")
                            .foregroundColor(appState.filter.isActive ? WLTheme.accent : WLTheme.textPrimary)
                    }
                }

                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button {
                            appState.loadSampleSession()
                        } label: {
                            Label("Load Sample Session", systemImage: "sparkles")
                        }
                        Divider()
                        Button {
                            if let url = appState.exportHARFileURL() {
                                harExportURL = url
                                showShareSheet = true
                            }
                        } label: {
                            Label("Export Session (.har)", systemImage: "square.and.arrow.up")
                        }
                        Button {
                            showHARImporter = true
                        } label: {
                            Label("Import HAR File", systemImage: "square.and.arrow.down")
                        }
                        Divider()
                        Button(role: .destructive) {
                            appState.clearFlows(keepPinned: true)
                        } label: {
                            Label("Clear Unpinned", systemImage: "trash")
                        }
                        Button(role: .destructive) {
                            appState.clearFlows(keepPinned: false)
                        } label: {
                            Label("Clear All Traffic", systemImage: "trash.fill")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .sheet(isPresented: $showFilterSheet) {
                FilterSheetView(filter: $appState.filter, availableDomains: appState.availableDomains)
            }
            .sheet(isPresented: $showShareSheet) {
                if let url = harExportURL {
                    ActivityViewController(activityItems: [url])
                }
            }
            .fileImporter(
                isPresented: $showHARImporter,
                allowedContentTypes: [.json, .data],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let url = urls.first {
                    appState.importHAR(from: url)
                }
            }
        }
    }

    private func flowNavigationRow(_ flow: CapturedFlow) -> some View {
        NavigationLink(destination: FlowInspectorView(flow: flow)) {
            FlowRowView(flow: flow)
        }
        .listRowBackground(WLTheme.surface)
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                appState.togglePin(flowID: flow.id)
            } label: {
                Label(flow.isPinned ? "Unpin" : "Pin", systemImage: flow.isPinned ? "pin.slash" : "pin")
            }
            .tint(WLTheme.amber)

            Button {
                appState.sendToRepeater(flow)
            } label: {
                Label("Repeat", systemImage: "repeat")
            }
            .tint(WLTheme.accent)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                appState.deleteFlow(flowID: flow.id)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .contextMenu {
            Button {
                appState.sendToRepeater(flow)
            } label: {
                Label("Send to Repeater", systemImage: "repeat")
            }
            Button {
                appState.sendToComposer(flow)
            } label: {
                Label("Open in API Client", systemImage: "paperplane")
            }
            Button {
                appState.sendToComparer(flow, slot: 0)
            } label: {
                Label("Compare as A", systemImage: "arrow.left.square")
            }
            Button {
                appState.sendToComparer(flow, slot: 1)
            } label: {
                Label("Compare as B", systemImage: "arrow.right.square")
            }
            Button {
                UIPasteboard.general.string = CurlCodec.exportCurl(flow: flow)
                appState.showToast("Copied as cURL")
            } label: {
                Label("Copy as cURL", systemImage: "terminal")
            }
            Button {
                UIPasteboard.general.string = flow.urlString
                appState.showToast("Copied URL")
            } label: {
                Label("Copy URL", systemImage: "link")
            }
            Divider()
            Button {
                appState.togglePin(flowID: flow.id)
            } label: {
                Label(flow.isPinned ? "Unpin Request" : "Pin Request", systemImage: "pin")
            }
            Button(role: .destructive) {
                appState.deleteFlow(flowID: flow.id)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    private func quickPill(_ title: String, icon: String? = nil, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon = icon {
                    Image(systemName: icon)
                        .font(.system(size: 10, weight: .semibold))
                }
                Text(title)
                    .font(.caption.weight(.semibold))
            }
            .foregroundColor(isActive ? .white : WLTheme.textSecondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                isActive ? AnyShapeStyle(WLTheme.accent) : AnyShapeStyle(WLTheme.surface),
                in: Capsule()
            )
            .overlay(Capsule().stroke(isActive ? Color.clear : WLTheme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func toggleContentType(_ type: String) {
        if appState.filter.contentTypes.contains(type) {
            appState.filter.contentTypes.remove(type)
        } else {
            appState.filter.contentTypes.insert(type)
        }
    }
}

struct ActivityViewController: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
