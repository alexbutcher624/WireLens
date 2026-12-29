import SwiftUI

struct ScriptEditorListView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        List {
            ForEach($appState.scriptRules) { $script in
                NavigationLink(destination: ScriptDetailEditorView(script: $script)) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(script.name).font(.subheadline.weight(.semibold))
                            Text(script.matcher.pattern)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(WLTheme.violet)
                        }
                        Spacer()
                        Toggle("", isOn: $script.isEnabled)
                            .labelsHidden()
                            .onChange(of: script.isEnabled) { _ in appState.persistRules() }
                    }
                }
                .listRowBackground(WLTheme.surface)
            }
            .onDelete { offsets in
                appState.scriptRules.remove(atOffsets: offsets)
                appState.persistRules()
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(WLTheme.canvas)
        .navigationTitle("JS Scripting")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    appState.scriptRules.append(ScriptRule(
                        name: "Script \(appState.scriptRules.count + 1)",
                        matcher: RuleMatcher(pattern: "*"),
                        sourceCode: ScriptRule.defaultTemplate,
                        isEnabled: true
                    ))
                    appState.persistRules()
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
    }
}

struct ScriptDetailEditorView: View {
    @Binding var script: ScriptRule
    @EnvironmentObject var appState: AppState
    @State private var testOutput: String = ""
    @State private var testError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                WLCard {
                    VStack(spacing: 10) {
                        TextField("Script Name", text: $script.name)
                            .font(.subheadline.weight(.semibold))
                        TextField("URL Pattern (e.g. *api*)", text: $script.matcher.pattern)
                            .font(.system(.caption, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Toggle("Enabled", isOn: $script.isEnabled)
                    }
                }

                // Quick Snippets bar
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(ScriptRule.snippets, id: \.title) { snippet in
                            Button(snippet.title) {
                                script.sourceCode = snippet.code
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundColor(WLTheme.violet)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(WLTheme.violet.opacity(0.14), in: Capsule())
                        }
                    }
                }

                TextEditor(text: $script.sourceCode)
                    .font(.system(size: 12, design: .monospaced))
                    .frame(minHeight: 280)
                    .padding(8)
                    .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(WLTheme.border, lineWidth: 1))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                Button {
                    let sample = appState.flows.first ?? SampleTrafficFactory.makeSampleFlows().first!
                    let res = ScriptingEngine.shared.testScript(script.sourceCode, against: sample)
                    testOutput = res.output
                    testError = res.error
                    script.lastRunStatus = res.error == nil ? "OK" : "Error"
                    appState.persistRules()
                } label: {
                    Label("Test Script Against Latest Flow", systemImage: "play.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(WLTheme.brandGradient, in: RoundedRectangle(cornerRadius: 12))
                }

                if let err = testError {
                    WLCard {
                        Text(err)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(WLTheme.rose)
                    }
                } else if !testOutput.isEmpty {
                    WLCard {
                        Text(testOutput)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(WLTheme.textPrimary)
                            .textSelection(.enabled)
                    }
                }
            }
            .padding()
        }
        .background(WLTheme.canvas)
        .navigationTitle(script.name)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { appState.persistRules() }
    }
}
