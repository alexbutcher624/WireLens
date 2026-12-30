import SwiftUI

struct MapRemoteView: View {
    @EnvironmentObject var appState: AppState
    @State private var showAdd = false

    var body: some View {
        List {
            if appState.mapRemotes.isEmpty {
                WLEmptyState(
                    icon: "arrow.left.arrow.right.circle",
                    title: "No Map Remote Rules",
                    message: "Redirect matching production URLs transparently to staging, localhost, or another API host.",
                    primaryTitle: "Add Map Remote",
                    primaryAction: { showAdd = true }
                )
                .listRowBackground(Color.clear)
            } else {
                ForEach($appState.mapRemotes) { $rule in
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(rule.name).font(.subheadline.weight(.semibold))
                            Text(rule.matcher.pattern)
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundColor(WLTheme.textSecondary)
                            Text("→ \(rule.targetScheme)://\(rule.targetHost):\(rule.targetPort)\(rule.targetPath)")
                                .font(.system(.caption2, design: .monospaced).weight(.semibold))
                                .foregroundColor(WLTheme.accent)
                                .lineLimit(1)
                        }
                        Spacer()
                        Toggle("", isOn: $rule.isEnabled)
                            .labelsHidden()
                            .onChange(of: rule.isEnabled) { _ in appState.persistRules() }
                    }
                    .listRowBackground(WLTheme.surface)
                }
                .onDelete { offsets in
                    appState.mapRemotes.remove(atOffsets: offsets)
                    appState.persistRules()
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(WLTheme.canvas)
        .navigationTitle("Map Remote")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { showAdd = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showAdd) {
            AddMapRemoteSheet()
        }
    }
}

private struct AddMapRemoteSheet: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var name = "Prod → Staging"
    @State private var pattern = "*api.example.com*"
    @State private var targetScheme = "https"
    @State private var targetHost = "staging.example.com"
    @State private var targetPort = 443
    @State private var targetPath = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Match") {
                    TextField("Rule Name", text: $name)
                    TextField("Source Pattern", text: $pattern)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section("Destination") {
                    Picker("Scheme", selection: $targetScheme) {
                        Text("https").tag("https")
                        Text("http").tag("http")
                    }
                    TextField("Target Host", text: $targetHost)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Port", value: $targetPort, format: .number)
                        .keyboardType(.numberPad)
                    TextField("Override Path (optional)", text: $targetPath)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .navigationTitle("New Map Remote")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        appState.mapRemotes.append(MapRemoteRule(
                            name: name,
                            matcher: RuleMatcher(pattern: pattern),
                            targetScheme: targetScheme,
                            targetHost: targetHost,
                            targetPort: targetPort,
                            targetPath: targetPath
                        ))
                        appState.persistRules()
                        dismiss()
                    }
                }
            }
        }
    }
}
