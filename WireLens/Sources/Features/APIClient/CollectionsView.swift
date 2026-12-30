import SwiftUI
import UniformTypeIdentifiers

struct CollectionsView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var showAdd = false
    @State private var showPostmanImporter = false
    @State private var newName = ""

    var body: some View {
        List {
            ForEach($appState.collections) { $col in
                Section {
                    if col.requests.isEmpty {
                        Text("No saved requests yet")
                            .font(.caption)
                            .foregroundColor(WLTheme.textTertiary)
                    } else {
                        ForEach(col.requests) { req in
                            Button {
                                appState.activeDraft = req
                                dismiss()
                            } label: {
                                HStack(spacing: 10) {
                                    MethodBadge(method: req.method)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(req.name)
                                            .font(.subheadline.weight(.medium))
                                            .foregroundColor(WLTheme.textPrimary)
                                        Text(req.url)
                                            .font(.system(.caption2, design: .monospaced))
                                            .foregroundColor(WLTheme.textSecondary)
                                            .lineLimit(1)
                                    }
                                }
                            }
                        }
                        .onDelete { offsets in
                            col.requests.remove(atOffsets: offsets)
                            appState.persistCollections()
                        }
                    }
                } header: {
                    Text(col.name)
                }
                .listRowBackground(WLTheme.surface)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(WLTheme.canvas)
        .navigationTitle("Collections")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button { showAdd = true } label: { Label("New Collection", systemImage: "folder.badge.plus") }
                    Button { showPostmanImporter = true } label: { Label("Import Postman JSON", systemImage: "square.and.arrow.down") }
                } label: {
                    Image(systemName: "plus.circle")
                }
            }
        }
        .fileImporter(
            isPresented: $showPostmanImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                appState.importPostmanCollection(from: url)
            }
        }
        .alert("New Collection", isPresented: $showAdd) {
            TextField("Collection name", text: $newName)
            Button("Cancel", role: .cancel) { newName = "" }
            Button("Create") {
                if !newName.trimmingCharacters(in: .whitespaces).isEmpty {
                    appState.collections.append(APICollection(name: newName))
                    appState.persistCollections()
                }
                newName = ""
            }
        }
    }
}
