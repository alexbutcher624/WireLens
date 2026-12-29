import SwiftUI

struct EnvironmentsView: View {
    @EnvironmentObject var appState: AppState
    @State private var showAddEnv = false
    @State private var newEnvName = ""

    var body: some View {
        List {
            ForEach($appState.environments) { $env in
                Section {
                    HStack {
                        Button {
                            appState.activeEnvironmentID = env.id
                            appState.persistEnvironments()
                        } label: {
                            Label(
                                appState.activeEnvironmentID == env.id ? "Active Environment" : "Set Active",
                                systemImage: appState.activeEnvironmentID == env.id ? "checkmark.circle.fill" : "circle"
                            )
                            .font(.caption.weight(.semibold))
                            .foregroundColor(appState.activeEnvironmentID == env.id ? WLTheme.emerald : WLTheme.textSecondary)
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        Button {
                            env.variables.append(EnvironmentVariable(key: "var_\(env.variables.count + 1)", value: ""))
                            appState.persistEnvironments()
                        } label: {
                            Label("Add Var", systemImage: "plus.circle")
                                .font(.caption.weight(.semibold))
                        }
                    }

                    ForEach($env.variables) { $variable in
                        HStack(spacing: 8) {
                            TextField("key", text: $variable.key)
                                .font(.system(.caption, design: .monospaced))
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .frame(maxWidth: 110)

                            if variable.isSecret {
                                SecureField("secret", text: $variable.value)
                                    .font(.system(.caption, design: .monospaced))
                            } else {
                                TextField("value", text: $variable.value)
                                    .font(.system(.caption, design: .monospaced))
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                            }

                            Button {
                                variable.isSecret.toggle()
                            } label: {
                                Image(systemName: variable.isSecret ? "eye.slash" : "eye")
                                    .font(.caption)
                                    .foregroundColor(WLTheme.textTertiary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .onDelete { offsets in
                        env.variables.remove(atOffsets: offsets)
                        appState.persistEnvironments()
                    }
                } header: {
                    Text(env.name)
                }
                .listRowBackground(WLTheme.surface)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(WLTheme.canvas)
        .navigationTitle("Environments")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { showAddEnv = true } label: { Image(systemName: "plus") }
            }
        }
        .alert("New Environment", isPresented: $showAddEnv) {
            TextField("Name (e.g. Production)", text: $newEnvName)
            Button("Cancel", role: .cancel) { newEnvName = "" }
            Button("Create") {
                if !newEnvName.trimmingCharacters(in: .whitespaces).isEmpty {
                    let env = APIEnvironment(name: newEnvName, variables: [])
                    appState.environments.append(env)
                    appState.activeEnvironmentID = env.id
                    appState.persistEnvironments()
                }
                newEnvName = ""
            }
        }
        .onDisappear { appState.persistEnvironments() }
    }
}
