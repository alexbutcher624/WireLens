import SwiftUI

struct SSLProxyingView: View {
    @EnvironmentObject var appState: AppState
    @State private var newPattern = ""
    @State private var newDecrypt = true

    var body: some View {
        List {
            Section {
                Toggle("Decrypt All HTTPS by Default", isOn: $appState.settings.sslDecryptAllByDefault)
                    .onChange(of: appState.settings.sslDecryptAllByDefault) { _ in appState.persistSettings() }
            } footer: {
                Text("Hosts marked 'Passthrough' bypass TLS interception — ideal for certificate-pinned apps like Apple services and banking.")
            }
            .listRowBackground(WLTheme.surface)

            Section("Add Host Rule") {
                HStack {
                    TextField("*.example.com", text: $newPattern)
                        .font(.system(.subheadline, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Picker("", selection: $newDecrypt) {
                        Text("Decrypt").tag(true)
                        Text("Bypass").tag(false)
                    }
                    .labelsHidden()
                    .frame(width: 110)
                    Button("Add") {
                        let trimmed = newPattern.trimmingCharacters(in: .whitespaces)
                        guard !trimmed.isEmpty else { return }
                        appState.sslEntries.append(SSLProxyEntry(hostPattern: trimmed, decrypt: newDecrypt))
                        newPattern = ""
                        appState.persistRules()
                    }
                    .fontWeight(.semibold)
                }
            }
            .listRowBackground(WLTheme.surface)

            Section("Host Rules") {
                ForEach($appState.sslEntries) { $entry in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.hostPattern)
                                .font(.system(.subheadline, design: .monospaced))
                            Text(entry.decrypt ? "Decrypt TLS" : "Passthrough")
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(entry.decrypt ? WLTheme.emerald : WLTheme.textTertiary)
                        }
                        Spacer()
                        Toggle("", isOn: $entry.isEnabled)
                            .labelsHidden()
                            .onChange(of: entry.isEnabled) { _ in appState.persistRules() }
                    }
                    .listRowBackground(WLTheme.surface)
                }
                .onDelete { offsets in
                    appState.sslEntries.remove(atOffsets: offsets)
                    appState.persistRules()
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(WLTheme.canvas)
        .navigationTitle("SSL Proxying")
    }
}
