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

    private var topDomains: [String] {
        let counts = Dictionary(grouping: appState.flows, by: { $0.host }).mapValues(\.count)
        return counts.sorted { $0.value > $1.value }.prefix(6).map(\.key)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                TrafficCaptureBar()
                    .padding(.horizontal)
                    .padding(.top, 2)

                // Quick filter + top domain chips strip
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        quickPill("All", isActive: !appState.filter.isActive) {
                            appState.filter.reset()
                        }
                        quickPill("Pinned", icon: "pin.fill", isActive: appState.filter.pinnedOnly) {
                            appState.filter.pinnedOnly.toggle()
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
                        quickPill("JSON", isActive: appState.filter.contentTypes.contains("json")) {
                            toggleContentType("json")
                        }
                        quickPill("WS", isActive: appState.filter.webSocketOnly) {
                            appState.filter.webSocketOnly.toggle()
                        }
                        quickPill(
                            appState.settings.groupByDomain ? "Grouped" : "List",
                            icon: appState.settings.groupByDomain ? "folder.fill" : "list.bullet",
                            isActive: appState.settings.groupByDomain
                        ) {
                            appState.settings.groupByDomain.toggle()
                            appState.persistSettings()
                        }
                        quickPill(
                            appState.isPausedUI ? "Paused" : "Live",
                            icon: appState.isPausedUI ? "pause.fill" : "dot.radiowaves.left.and.right",
                            isActive: appState.isPausedUI
                        ) {
                            appState.isPausedUI.toggle()
                        }

                        // Auto-populated domain chips
                        ForEach(topDomains, id: \.self) { domain in
                            let selected = appState.filter.selectedDomain == domain
                            quickPill(domain, isActive: selected) {
                                appState.filter.selectedDomain = selected ? nil : domain
                            }
                        }
                    }
                    .padding(.horizontal)
                }

                if appState.filteredFlows.isEmpty {
                    if appState.flows.isEmpty {
                        WLEmptyState(
                            icon: "waveform.path.ecg",
                            title: "Start Capturing in Seconds",
                            message: "Use the built-in Browser for zero-setup HTTPS capture, install the Root CA for Wi-Fi proxy capture, or load sample traffic.",
                            primaryTitle: "Open Intercept Browser",
                            primaryAction: { appState.selectedTab = .browser },
                            secondaryTitle: "Load Sample Session",
                            secondaryAction: { appState.loadSampleSession() }
                        )
                    } else {
                        WLEmptyState(
                            icon: "line.3.horizontal.decrease.circle",
                            title: "No Matching Requests",
                            message: "Your current search or filter hid all \(appState.flows.count) requests.",
                            primaryTitle: "Reset Filters",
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
            .navigationTitle("WireLens")
            .searchable(text: $appState.filter.searchText, prompt: "Search URL, header, body, regex…")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    HStack(spacing: 10) {
                        Button {
                            showFilterSheet = true
                        } label: {
                            Image(systemName: appState.filter.isActive
                                  ? "line.3.horizontal.decrease.circle.fill"
                                  : "line.3.horizontal.decrease.circle")
                                .foregroundColor(appState.filter.isActive ? WLTheme.accent : WLTheme.textPrimary)
                        }
                    }
                }

                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 12) {
                        Button {
                            appState.openTool(.settings)
                        } label: {
                            Image(systemName: "gearshape")
                        }

                        Menu {
                            Button {
                                Task { await appState.runSelfTestRequest() }
                            } label: {
                                Label("Run Live Self-Test Request", systemImage: "bolt.fill")
                            }
                            Button {
                                appState.loadSampleSession()
                            } label: {
                                Label("Load Sample Session", systemImage: "sparkles")
                            }
                            Button {
                                appState.openTool(.proxyLog)
                            } label: {
                                Label("Connection Log", systemImage: "terminal")
                            }
                            Button {
                                appState.openTool(.certGuide)
                            } label: {
                                Label("Root CA Setup Wizard", systemImage: "lock.shield")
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
                appState.sendToRepeater(flow)
            } label: {
                Label("Repeat", systemImage: "repeat")
            }
            .tint(WLTheme.accent)

            Button {
                appState.togglePin(flowID: flow.id)
            } label: {
                Label(flow.isPinned ? "Unpin" : "Pin", systemImage: flow.isPinned ? "pin.slash" : "pin")
            }
            .tint(WLTheme.amber)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                appState.deleteFlow(flowID: flow.id)
            } label: {
                Label("Delete", systemImage: "trash")
            }
            Button {
                appState.quickMock(from: flow)
            } label: {
                Label("Mock", systemImage: "doc.badge.gearshape")
            }
            .tint(WLTheme.teal)
        }
        .contextMenu {
            Button { appState.sendToRepeater(flow) } label: { Label("Send to Repeater", systemImage: "repeat") }
            Button { appState.sendToComposer(flow) } label: { Label("Open in API Client", systemImage: "paperplane") }
            Button { appState.sendToComparer(flow, slot: 0) } label: { Label("Compare as A", systemImage: "arrow.left.square") }
            Button { appState.sendToComparer(flow, slot: 1) } label: { Label("Compare as B", systemImage: "arrow.right.square") }
            Divider()
            Menu("Copy Code") {
                ForEach(CodeGenerator.Language.allCases) { lang in
                    Button(lang.rawValue) {
                        UIPasteboard.general.string = CodeGenerator.generate(lang, flow: flow)
                        appState.showToast("Copied as \(lang.rawValue)")
                    }
                }
            }
            Menu("Quick Rule") {
                Button { appState.quickMock(from: flow) } label: { Label("Create Map Local Mock", systemImage: "doc.badge.gearshape") }
                Button { appState.quickBreakpoint(from: flow) } label: { Label("Create Breakpoint", systemImage: "pause.circle") }
                Button(role: .destructive) { appState.quickBlock(host: flow.host) } label: { Label("Block \(flow.host)", systemImage: "hand.raised") }
            }
            Divider()
            Button { appState.togglePin(flowID: flow.id) } label: {
                Label(flow.isPinned ? "Unpin" : "Pin", systemImage: "pin")
            }
            Button(role: .destructive) { appState.deleteFlow(flowID: flow.id) } label: {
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
                    .lineLimit(1)
            }
            .foregroundColor(isActive ? .white : WLTheme.textSecondary)
            .padding(.horizontal, 11)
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
