import SwiftUI

struct HostOverridesView: View {
    @EnvironmentObject var appState: AppState
    @State private var newHost = ""
    @State private var newIP = "127.0.0.1"

    var body: some View {
        List {
            Section("Add DNS / Hosts Override") {
                TextField("api.example.com", text: $newHost)
                    .font(.system(.subheadline, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("127.0.0.1", text: $newIP)
                    .font(.system(.subheadline, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .keyboardType(.numbersAndPunctuation)
                Button("Add Override") {
                    let h = newHost.trimmingCharacters(in: .whitespaces)
                    let ip = newIP.trimmingCharacters(in: .whitespaces)
                    guard !h.isEmpty && !ip.isEmpty else { return }
                    appState.hostOverrides.append(HostOverrideRule(hostname: h, ipAddress: ip))
                    newHost = ""
                    appState.persistRules()
                }
                .fontWeight(.semibold)
            }
            .listRowBackground(WLTheme.surface)

            Section("Active Overrides") {
                if appState.hostOverrides.isEmpty {
                    Text("No DNS overrides configured")
                        .font(.caption)
                        .foregroundColor(WLTheme.textTertiary)
                } else {
                    ForEach($appState.hostOverrides) { $rule in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rule.hostname)
                                    .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                                Text("→ \(rule.ipAddress)")
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundColor(WLTheme.accent)
                            }
                            Spacer()
                            Toggle("", isOn: $rule.isEnabled)
                                .labelsHidden()
                                .onChange(of: rule.isEnabled) { _ in appState.persistRules() }
                        }
                    }
                    .onDelete { offsets in
                        appState.hostOverrides.remove(atOffsets: offsets)
                        appState.persistRules()
                    }
                }
            }
            .listRowBackground(WLTheme.surface)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(WLTheme.canvas)
        .navigationTitle("DNS / Hosts")
    }
}
