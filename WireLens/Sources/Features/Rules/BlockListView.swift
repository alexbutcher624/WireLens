import SwiftUI

struct BlockListView: View {
    @EnvironmentObject var appState: AppState
    @State private var showAdd = false

    var body: some View {
        List {
            ForEach($appState.blockRules) { $rule in
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(rule.name).font(.subheadline.weight(.semibold))
                        Text(rule.matcher.pattern)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(WLTheme.textSecondary)
                        Text(rule.mode.rawValue)
                            .font(.caption2)
                            .foregroundColor(WLTheme.rose)
                    }
                    Spacer()
                    Toggle("", isOn: $rule.isEnabled)
                        .labelsHidden()
                        .onChange(of: rule.isEnabled) { _ in appState.persistRules() }
                }
                .listRowBackground(WLTheme.surface)
            }
            .onDelete { offsets in
                appState.blockRules.remove(atOffsets: offsets)
                appState.persistRules()
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(WLTheme.canvas)
        .navigationTitle("Block List")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { showAdd = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showAdd) {
            AddBlockRuleSheet()
        }
    }
}

private struct AddBlockRuleSheet: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var name = "Block Endpoint"
    @State private var pattern = "*.example-ads.invalid"
    @State private var mode: BlockRule.Mode = .status403
    @State private var isRegex = false

    var body: some View {
        NavigationStack {
            Form {
                TextField("Rule Name", text: $name)
                TextField("Host / URL Pattern", text: $pattern)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Toggle("Regex Match", isOn: $isRegex)
                Picker("Block Action", selection: $mode) {
                    ForEach(BlockRule.Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
            }
            .navigationTitle("New Block Rule")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        appState.blockRules.append(BlockRule(
                            name: name,
                            matcher: RuleMatcher(pattern: pattern, isRegex: isRegex),
                            mode: mode
                        ))
                        appState.persistRules()
                        dismiss()
                    }
                }
            }
        }
    }
}
