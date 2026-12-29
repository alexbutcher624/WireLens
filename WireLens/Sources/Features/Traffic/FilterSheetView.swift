import SwiftUI

struct FilterSheetView: View {
    @Binding var filter: TrafficFilter
    let availableDomains: [String]
    @Environment(\.dismiss) private var dismiss

    private let allMethods = ["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS", "HEAD", "CONNECT"]
    private let statusChoices: [(Int, String)] = [(2, "2xx"), (3, "3xx"), (4, "4xx"), (5, "5xx")]
    private let contentChoices: [(String, String)] = [
        ("json", "JSON"), ("xml", "XML"), ("html", "HTML"),
        ("form", "Form"), ("image", "Image"), ("ws", "WebSocket")
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("Keyword Search") {
                    TextField("URL, header, body, or regex…", text: $filter.searchText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Toggle("Use Regular Expression", isOn: $filter.useRegex)
                    Toggle("Search inside Headers & Body", isOn: $filter.searchHeadersAndBody)
                }

                Section("Quick Toggles") {
                    Toggle("Pinned Requests Only", isOn: $filter.pinnedOnly)
                    Toggle("WebSocket Sessions Only", isOn: $filter.webSocketOnly)
                }

                Section("HTTP Method") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 74))], spacing: 8) {
                        ForEach(allMethods, id: \.self) { method in
                            chipButton(
                                label: method,
                                isSelected: filter.methods.contains(method),
                                color: WLTheme.methodColor(method)
                            ) {
                                if filter.methods.contains(method) {
                                    filter.methods.remove(method)
                                } else {
                                    filter.methods.insert(method)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Status Code") {
                    HStack(spacing: 8) {
                        ForEach(statusChoices, id: \.0) { cat, label in
                            chipButton(
                                label: label,
                                isSelected: filter.statusCategories.contains(cat),
                                color: WLTheme.statusColor(code: cat * 100)
                            ) {
                                if filter.statusCategories.contains(cat) {
                                    filter.statusCategories.remove(cat)
                                } else {
                                    filter.statusCategories.insert(cat)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Content Type") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 84))], spacing: 8) {
                        ForEach(contentChoices, id: \.0) { key, label in
                            chipButton(
                                label: label,
                                isSelected: filter.contentTypes.contains(key),
                                color: WLTheme.accent
                            ) {
                                if filter.contentTypes.contains(key) {
                                    filter.contentTypes.remove(key)
                                } else {
                                    filter.contentTypes.insert(key)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }

                if !availableDomains.isEmpty {
                    Section("Domain") {
                        Picker("Selected Domain", selection: $filter.selectedDomain) {
                            Text("All Domains").tag(String?.none)
                            ForEach(availableDomains, id: \.self) { domain in
                                Text(domain).tag(Optional(domain))
                            }
                        }
                    }
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Reset") { filter.reset() }
                        .foregroundColor(WLTheme.rose)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private func chipButton(label: String, isSelected: Bool, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(.caption, design: .monospaced).weight(.semibold))
                .foregroundColor(isSelected ? .white : color)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(isSelected ? color : color.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }
}
