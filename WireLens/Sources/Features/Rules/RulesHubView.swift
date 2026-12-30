import SwiftUI

struct RulesHubView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var breakpointCoordinator: BreakpointCoordinator

    var body: some View {
        NavigationStack {
            List {
                Section("Quick Proxy Controls") {
                    Toggle(isOn: $appState.settings.noCaching) {
                        Label("No Caching", systemImage: "arrow.counterclockwise.circle")
                    }
                    .onChange(of: appState.settings.noCaching) { _ in appState.persistSettings() }

                    Picker("Network Conditions", selection: $appState.settings.throttleProfile) {
                        ForEach(NetworkThrottleProfile.allCases) { profile in
                            Text(profile.rawValue).tag(profile)
                        }
                    }
                    .onChange(of: appState.settings.throttleProfile) { _ in appState.persistSettings() }
                }
                .listRowBackground(WLTheme.surface)

                Section("Traffic Interception") {
                    NavigationLink(destination: BreakpointRulesView()) {
                        ruleRow(
                            title: "Breakpoints",
                            subtitle: "Pause, inspect & edit live requests/responses",
                            icon: "pause.circle.fill",
                            color: WLTheme.orange,
                            count: appState.breakpoints.filter(\.isEnabled).count,
                            badgeAlert: !breakpointCoordinator.queue.isEmpty ? "\(breakpointCoordinator.queue.count) paused" : nil
                        )
                    }

                    NavigationLink(destination: MapLocalView()) {
                        ruleRow(
                            title: "Map Local",
                            subtitle: "Return mock JSON/HTML/files locally",
                            icon: "doc.badge.gearshape.fill",
                            color: WLTheme.teal,
                            count: appState.mapLocals.filter(\.isEnabled).count
                        )
                    }

                    NavigationLink(destination: MapRemoteView()) {
                        ruleRow(
                            title: "Map Remote",
                            subtitle: "Redirect prod hosts to staging or localhost",
                            icon: "arrow.left.arrow.right.circle.fill",
                            color: WLTheme.accent,
                            count: appState.mapRemotes.filter(\.isEnabled).count
                        )
                    }

                    NavigationLink(destination: BlockListView()) {
                        ruleRow(
                            title: "Block List",
                            subtitle: "Return 403/404 or close matching sockets",
                            icon: "hand.raised.fill",
                            color: WLTheme.rose,
                            count: appState.blockRules.filter(\.isEnabled).count
                        )
                    }

                    NavigationLink(destination: RewriteRulesView()) {
                        ruleRow(
                            title: "Rewrite Rules",
                            subtitle: "Modify headers, bodies, status or URLs",
                            icon: "arrow.triangle.2.circlepath.circle.fill",
                            color: WLTheme.sky,
                            count: appState.rewriteRules.filter(\.isEnabled).count
                        )
                    }
                }
                .listRowBackground(WLTheme.surface)

                Section("Programmable, DNS & TLS") {
                    NavigationLink(destination: ScriptEditorListView()) {
                        ruleRow(
                            title: "JavaScript Scripting",
                            subtitle: "JavaScriptCore onRequest / onResponse hooks",
                            icon: "curlybraces.square.fill",
                            color: WLTheme.violet,
                            count: appState.scriptRules.filter(\.isEnabled).count
                        )
                    }

                    NavigationLink(destination: HostOverridesView()) {
                        ruleRow(
                            title: "DNS / Hosts Override",
                            subtitle: "Spoof hostnames to custom IP addresses",
                            icon: "server.rack",
                            color: WLTheme.amber,
                            count: appState.hostOverrides.filter(\.isEnabled).count
                        )
                    }

                    NavigationLink(destination: SSLProxyingView()) {
                        ruleRow(
                            title: "SSL Proxying List",
                            subtitle: "Decrypt vs passthrough rules for TLS hosts",
                            icon: "lock.shield.fill",
                            color: WLTheme.emerald,
                            count: appState.sslEntries.filter(\.isEnabled).count
                        )
                    }
                }
                .listRowBackground(WLTheme.surface)
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(WLTheme.canvas)
            .navigationTitle("Rules")
        }
    }

    private func ruleRow(
        title: String,
        subtitle: String,
        icon: String,
        color: Color,
        count: Int,
        badgeAlert: String? = nil
    ) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(color.opacity(0.15))
                    .frame(width: 38, height: 38)
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(color)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundColor(WLTheme.textPrimary)
                    if let alert = badgeAlert {
                        Text(alert)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(WLTheme.orange, in: Capsule())
                    }
                }
                Text(subtitle).font(.caption).foregroundColor(WLTheme.textSecondary).lineLimit(2)
            }
            Spacer()
            Text("\(count)")
                .font(.system(.caption, design: .monospaced).weight(.semibold))
                .foregroundColor(count > 0 ? color : WLTheme.textTertiary)
        }
        .padding(.vertical, 4)
    }
}

struct BreakpointRulesView: View {
    @EnvironmentObject var appState: AppState
    @State private var showAddSheet = false

    var body: some View {
        List {
            if appState.breakpoints.isEmpty {
                WLEmptyState(
                    icon: "pause.circle",
                    title: "No Breakpoints",
                    message: "Add a URL pattern to pause matching live requests or responses and edit them before continuing.",
                    primaryTitle: "Add Breakpoint",
                    primaryAction: { showAddSheet = true }
                )
                .listRowBackground(Color.clear)
            } else {
                ForEach($appState.breakpoints) { $rule in
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(rule.name).font(.subheadline.weight(.semibold))
                            Text("\(rule.matcher.method) \(rule.matcher.pattern)")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(WLTheme.textSecondary)
                            Text("\(rule.interceptRequest ? "Request" : "") \(rule.interceptResponse ? "Response" : "")")
                                .font(.caption2)
                                .foregroundColor(WLTheme.orange)
                        }
                        Spacer()
                        Toggle("", isOn: $rule.isEnabled)
                            .labelsHidden()
                            .onChange(of: rule.isEnabled) { _ in appState.persistRules() }
                    }
                    .listRowBackground(WLTheme.surface)
                }
                .onDelete { offsets in
                    appState.breakpoints.remove(atOffsets: offsets)
                    appState.persistRules()
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(WLTheme.canvas)
        .navigationTitle("Breakpoints")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { showAddSheet = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showAddSheet) {
            AddBreakpointSheet()
        }
    }
}

private struct AddBreakpointSheet: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var name = "API Breakpoint"
    @State private var pattern = "*api*"
    @State private var method = "ANY"
    @State private var isRegex = false
    @State private var interceptRequest = true
    @State private var interceptResponse = true

    var body: some View {
        NavigationStack {
            Form {
                Section("Rule") {
                    TextField("Name", text: $name)
                    TextField("URL / Host Pattern", text: $pattern)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Picker("Method", selection: $method) {
                        ForEach(["ANY", "GET", "POST", "PUT", "PATCH", "DELETE"], id: \.self) { Text($0).tag($0) }
                    }
                    Toggle("Regex Match", isOn: $isRegex)
                }
                Section("Intercept Phase") {
                    Toggle("Pause Request", isOn: $interceptRequest)
                    Toggle("Pause Response", isOn: $interceptResponse)
                }
            }
            .navigationTitle("New Breakpoint")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        appState.breakpoints.append(BreakpointRule(
                            name: name,
                            matcher: RuleMatcher(pattern: pattern, isRegex: isRegex, method: method),
                            interceptRequest: interceptRequest,
                            interceptResponse: interceptResponse
                        ))
                        appState.persistRules()
                        dismiss()
                    }
                }
            }
        }
    }
}
