import SwiftUI

struct RewriteRulesView: View {
    @EnvironmentObject var appState: AppState
    @State private var showAdd = false

    var body: some View {
        List {
            if appState.rewriteRules.isEmpty {
                WLEmptyState(
                    icon: "arrow.triangle.2.circlepath",
                    title: "No Rewrite Rules",
                    message: "Inject headers, rewrite response bodies, override status codes, or redirect traffic dynamically.",
                    primaryTitle: "Add Rewrite Rule",
                    primaryAction: { showAdd = true }
                )
                .listRowBackground(Color.clear)
            } else {
                ForEach($appState.rewriteRules) { $rule in
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(rule.name).font(.subheadline.weight(.semibold))
                            Text("\(rule.actionType.rawValue) • \(rule.matcher.pattern)")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(WLTheme.sky)
                            Text(rule.replaceValue)
                                .font(.caption2)
                                .foregroundColor(WLTheme.textSecondary)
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
                    appState.rewriteRules.remove(atOffsets: offsets)
                    appState.persistRules()
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(WLTheme.canvas)
        .navigationTitle("Rewrite Rules")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { showAdd = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showAdd) {
            AddRewriteRuleSheet()
        }
    }
}

private struct AddRewriteRuleSheet: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var name = "Inject Debug Header"
    @State private var pattern = "*"
    @State private var actionType: RewriteRule.ActionType = .addResponseHeader
    @State private var key = "X-WireLens-Debug"
    @State private var findValue = ""
    @State private var replaceValue = "1"
    @State private var isRegex = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Match") {
                    TextField("Name", text: $name)
                    TextField("URL Pattern", text: $pattern)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section("Action") {
                    Picker("Type", selection: $actionType) {
                        ForEach(RewriteRule.ActionType.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    if actionType == .addRequestHeader || actionType == .addResponseHeader ||
                       actionType == .removeRequestHeader || actionType == .removeResponseHeader {
                        TextField("Header Name", text: $key)
                            .textInputAutocapitalization(.never)
                    }
                    if actionType == .replaceRequestBody || actionType == .replaceResponseBody {
                        TextField("Find text / regex", text: $findValue)
                            .textInputAutocapitalization(.never)
                        Toggle("Regex Replace", isOn: $isRegex)
                    }
                    if actionType != .removeRequestHeader && actionType != .removeResponseHeader {
                        TextField("Value / Replacement / Status", text: $replaceValue)
                            .textInputAutocapitalization(.never)
                    }
                }
            }
            .navigationTitle("New Rewrite Rule")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        appState.rewriteRules.append(RewriteRule(
                            name: name,
                            matcher: RuleMatcher(pattern: pattern),
                            actionType: actionType,
                            key: key,
                            findValue: findValue,
                            replaceValue: replaceValue,
                            isRegexReplace: isRegex
                        ))
                        appState.persistRules()
                        dismiss()
                    }
                }
            }
        }
    }
}
