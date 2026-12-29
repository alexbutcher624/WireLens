import SwiftUI

struct MapLocalView: View {
    @EnvironmentObject var appState: AppState
    @State private var showAdd = false

    var body: some View {
        List {
            if appState.mapLocals.isEmpty {
                WLEmptyState(
                    icon: "doc.badge.gearshape",
                    title: "No Map Local Rules",
                    message: "Mock API responses instantly with custom JSON, status codes, headers, and optional latency.",
                    primaryTitle: "Add Mock Rule",
                    primaryAction: { showAdd = true }
                )
                .listRowBackground(Color.clear)
            } else {
                ForEach($appState.mapLocals) { $rule in
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(rule.name).font(.subheadline.weight(.semibold))
                                StatusBadge(code: rule.statusCode, state: .completed)
                            }
                            Text("\(rule.matcher.method) \(rule.matcher.pattern)")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(WLTheme.textSecondary)
                            Text(rule.contentType)
                                .font(.caption2)
                                .foregroundColor(WLTheme.teal)
                        }
                        Spacer()
                        Toggle("", isOn: $rule.isEnabled)
                            .labelsHidden()
                            .onChange(of: rule.isEnabled) { _ in appState.persistRules() }
                    }
                    .listRowBackground(WLTheme.surface)
                }
                .onDelete { offsets in
                    appState.mapLocals.remove(atOffsets: offsets)
                    appState.persistRules()
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(WLTheme.canvas)
        .navigationTitle("Map Local")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { showAdd = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showAdd) {
            AddMapLocalSheet()
        }
    }
}

private struct AddMapLocalSheet: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var name = "Mock Feature Flags"
    @State private var pattern = "*feature-flags*"
    @State private var statusCode = 200
    @State private var contentType = "application/json"
    @State private var delayMs = 0
    @State private var bodyText = "{\n  \"dark_mode\": true,\n  \"beta_enabled\": true\n}"

    var body: some View {
        NavigationStack {
            Form {
                Section("Match") {
                    TextField("Rule Name", text: $name)
                    TextField("URL Pattern", text: $pattern)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section("Mock Response") {
                    Stepper("Status: \(statusCode)", value: $statusCode, in: 100...599)
                    TextField("Content-Type", text: $contentType)
                        .textInputAutocapitalization(.never)
                    Stepper("Delay: \(delayMs) ms", value: $delayMs, in: 0...5000, step: 50)
                    TextEditor(text: $bodyText)
                        .font(.system(.caption, design: .monospaced))
                        .frame(minHeight: 160)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .navigationTitle("New Map Local")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        appState.mapLocals.append(MapLocalRule(
                            name: name,
                            matcher: RuleMatcher(pattern: pattern),
                            statusCode: statusCode,
                            contentType: contentType,
                            bodyText: bodyText,
                            delayMs: delayMs
                        ))
                        appState.persistRules()
                        dismiss()
                    }
                }
            }
        }
    }
}
