import SwiftUI

struct APIClientView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.colorScheme) var colorScheme

    enum ComposerTab: String, CaseIterable, Identifiable {
        case params = "Params"
        case headers = "Headers"
        case body = "Body"
        case auth = "Auth"
        var id: String { rawValue }
    }

    @State private var selectedTab: ComposerTab = .params
    @State private var isSending = false
    @State private var lastResponse: CapturedFlow?
    @State private var showCurlImport = false
    @State private var curlInput = ""
    @State private var showSaveToCollection = false

    private let methods = ["GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "OPTIONS"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Environment selector pill + quick links
                    HStack(spacing: 8) {
                        Menu {
                            Button("No Environment") {
                                appState.activeEnvironmentID = nil
                                appState.persistEnvironments()
                            }
                            ForEach(appState.environments) { env in
                                Button(env.name) {
                                    appState.activeEnvironmentID = env.id
                                    appState.persistEnvironments()
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "globe.badge.chevron.backward")
                                    .font(.caption)
                                Text(appState.activeEnvironment()?.name ?? "No Env")
                                    .font(.caption.weight(.semibold))
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 9))
                            }
                            .foregroundColor(WLTheme.accent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(WLTheme.accent.opacity(0.12), in: Capsule())
                        }

                        Spacer()

                        NavigationLink(destination: CollectionsView()) {
                            Label("Collections", systemImage: "folder.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(WLTheme.textSecondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(WLTheme.surface, in: Capsule())
                                .overlay(Capsule().stroke(WLTheme.border, lineWidth: 1))
                        }

                        NavigationLink(destination: EnvironmentsView()) {
                            Image(systemName: "slider.vertical.3")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(WLTheme.textSecondary)
                                .padding(8)
                                .background(WLTheme.surface, in: Circle())
                                .overlay(Circle().stroke(WLTheme.border, lineWidth: 1))
                        }
                    }

                    // URL & Send bar
                    WLCard(padding: 10) {
                        VStack(spacing: 10) {
                            HStack(spacing: 8) {
                                Menu {
                                    ForEach(methods, id: \.self) { m in
                                        Button(m) { appState.activeDraft.method = m }
                                    }
                                } label: {
                                    MethodBadge(method: appState.activeDraft.method)
                                }

                                TextField("https://api.example.com/v1/resource", text: $appState.activeDraft.url)
                                    .font(.system(.subheadline, design: .monospaced))
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .keyboardType(.URL)
                            }

                            HStack(spacing: 8) {
                                Button {
                                    Task { await sendRequest() }
                                } label: {
                                    HStack(spacing: 6) {
                                        if isSending {
                                            ProgressView().tint(.white).scaleEffect(0.8)
                                        } else {
                                            Image(systemName: "paperplane.fill")
                                        }
                                        Text(isSending ? "Sending…" : "Send Request")
                                            .fontWeight(.semibold)
                                    }
                                    .font(.subheadline)
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(WLTheme.brandGradient, in: RoundedRectangle(cornerRadius: 10))
                                }
                                .disabled(isSending)

                                Menu {
                                    Button {
                                        showCurlImport = true
                                    } label: {
                                        Label("Import cURL", systemImage: "square.and.arrow.down")
                                    }
                                    Button {
                                        UIPasteboard.general.string = CurlCodec.exportCurl(
                                            method: appState.activeDraft.method,
                                            url: appState.resolvedString(appState.activeDraft.url),
                                            headers: appState.activeDraft.headers,
                                            body: appState.activeDraft.bodyMode == .graphql ? appState.activeDraft.graphQLQuery : appState.activeDraft.bodyText
                                        )
                                        appState.showToast("Copied as cURL")
                                    } label: {
                                        Label("Copy as cURL", systemImage: "terminal")
                                    }
                                    Button {
                                        showSaveToCollection = true
                                    } label: {
                                        Label("Save to Collection", systemImage: "bookmark.fill")
                                    }
                                } label: {
                                    Image(systemName: "ellipsis")
                                        .font(.headline)
                                        .foregroundColor(WLTheme.textPrimary)
                                        .frame(width: 44, height: 42)
                                        .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 10))
                                }
                            }
                        }
                    }

                    // Composer tabs
                    Picker("Section", selection: $selectedTab) {
                        ForEach(ComposerTab.allCases) { tab in
                            Text(tab.rawValue).tag(tab)
                        }
                    }
                    .pickerStyle(.segmented)

                    WLCard {
                        switch selectedTab {
                        case .params:
                            VStack(alignment: .leading, spacing: 8) {
                                Text("QUERY PARAMETERS")
                                    .font(.caption2.weight(.bold))
                                    .foregroundColor(WLTheme.textTertiary)
                                HeaderListEditor(items: $appState.activeDraft.params, keyPlaceholder: "key", valuePlaceholder: "value")
                            }
                        case .headers:
                            VStack(alignment: .leading, spacing: 8) {
                                Text("HEADERS (supports {{var}})")
                                    .font(.caption2.weight(.bold))
                                    .foregroundColor(WLTheme.textTertiary)
                                HeaderListEditor(items: $appState.activeDraft.headers)
                            }
                        case .body:
                            bodyEditor
                        case .auth:
                            authEditor
                        }
                    }

                    // Response preview card
                    if let res = lastResponse {
                        WLCard {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    StatusBadge(code: res.statusCode, state: res.state)
                                    Text(res.shortDurationLabel)
                                        .font(.system(.caption, design: .monospaced))
                                        .foregroundColor(WLTheme.textSecondary)
                                    Text(ByteFormat.human(res.responseSizeBytes))
                                        .font(.system(.caption, design: .monospaced))
                                        .foregroundColor(WLTheme.textTertiary)
                                    Spacer()
                                    NavigationLink(destination: FlowInspectorView(flow: res)) {
                                        Text("Inspect")
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(WLTheme.accent)
                                    }
                                }

                                if let err = res.errorMessage {
                                    Text(err)
                                        .font(.system(.caption, design: .monospaced))
                                        .foregroundColor(WLTheme.rose)
                                } else {
                                    let pretty = JSONTreeBuilder.prettyPrint(data: res.responseBody, contentType: res.contentType)
                                    ScrollView(.horizontal) {
                                        Text(SyntaxHighlighter.highlight(pretty, contentType: res.contentType, isDark: colorScheme == .dark))
                                            .font(.system(.caption, design: .monospaced))
                                            .textSelection(.enabled)
                                    }
                                    .frame(maxHeight: 280, alignment: .topLeading)
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 10))
                                }
                            }
                        }
                    }
                }
                .padding()
            }
            .scrollDismissesKeyboard(.interactively)
            .background(WLTheme.canvas)
            .navigationTitle("API Client")
            .sheet(isPresented: $showCurlImport) {
                NavigationStack {
                    Form {
                        Section("Paste cURL Command") {
                            TextEditor(text: $curlInput)
                                .font(.system(.caption, design: .monospaced))
                                .frame(minHeight: 180)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                    }
                    .navigationTitle("Import cURL")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showCurlImport = false } }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Import") {
                                if let draft = CurlCodec.parseCurl(curlInput) {
                                    appState.activeDraft = draft
                                    appState.showToast("cURL imported")
                                } else {
                                    appState.showToast("Could not parse cURL")
                                }
                                curlInput = ""
                                showCurlImport = false
                            }
                        }
                    }
                }
            }
            .sheet(isPresented: $showSaveToCollection) {
                SaveToCollectionSheet(draft: appState.activeDraft)
            }
        }
    }

    private var bodyEditor: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Mode", selection: $appState.activeDraft.bodyMode) {
                ForEach(RequestBodyMode.allCases) { m in
                    Text(m.rawValue).tag(m)
                }
            }
            .pickerStyle(.segmented)

            switch appState.activeDraft.bodyMode {
            case .none:
                Text("This request has no body payload.")
                    .font(.caption)
                    .foregroundColor(WLTheme.textSecondary)
            case .graphql:
                HStack {
                    Text("GRAPHQL QUERY")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(WLTheme.textTertiary)
                    Spacer()
                    Button("Introspect Schema") {
                        appState.activeDraft.method = "POST"
                        appState.activeDraft.graphQLQuery = """
                        query IntrospectionQuery {
                          __schema {
                            queryType { name }
                            mutationType { name }
                            types {
                              name
                              kind
                              fields { name }
                            }
                          }
                        }
                        """
                        appState.activeDraft.graphQLVariables = "{}"
                        appState.showToast("Loaded introspection query")
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(WLTheme.accent)
                }
                TextEditor(text: $appState.activeDraft.graphQLQuery)
                    .font(.system(.caption, design: .monospaced))
                    .frame(minHeight: 120)
                    .padding(6)
                    .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                Text("VARIABLES (JSON)")
                    .font(.caption2.weight(.bold))
                    .foregroundColor(WLTheme.textTertiary)
                TextEditor(text: $appState.activeDraft.graphQLVariables)
                    .font(.system(.caption, design: .monospaced))
                    .frame(minHeight: 80)
                    .padding(6)
                    .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

            case .json, .raw, .form:
                HStack {
                    Text(appState.activeDraft.bodyMode.rawValue.uppercased())
                        .font(.caption2.weight(.bold))
                        .foregroundColor(WLTheme.textTertiary)
                    Spacer()
                    if appState.activeDraft.bodyMode == .json {
                        Button("Format JSON") {
                            appState.activeDraft.bodyText = EncoderDecoder.transform(appState.activeDraft.bodyText, using: .jsonPretty)
                        }
                        .font(.caption2.weight(.semibold))
                    }
                }
                TextEditor(text: $appState.activeDraft.bodyText)
                    .font(.system(.caption, design: .monospaced))
                    .frame(minHeight: 150)
                    .padding(6)
                    .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
        }
    }

    private var authEditor: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Auth Type", selection: $appState.activeDraft.auth.type) {
                ForEach(AuthType.allCases) { type in
                    Text(type.rawValue).tag(type)
                }
            }

            switch appState.activeDraft.auth.type {
            case .none:
                Text("No authentication header will be added.")
                    .font(.caption)
                    .foregroundColor(WLTheme.textSecondary)
            case .bearer, .jwt:
                TextField("Bearer / JWT Token", text: $appState.activeDraft.auth.bearerToken)
                    .font(.system(.caption, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(10)
                    .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
                if appState.activeDraft.auth.type == .jwt && !appState.activeDraft.auth.bearerToken.isEmpty {
                    Text(EncoderDecoder.decodeJWT(appState.activeDraft.auth.bearerToken))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(WLTheme.textSecondary)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
                }
            case .basic:
                TextField("Username", text: $appState.activeDraft.auth.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(10)
                    .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
                SecureField("Password", text: $appState.activeDraft.auth.password)
                    .padding(10)
                    .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
            case .apiKey:
                TextField("Key Name (e.g. X-API-Key)", text: $appState.activeDraft.auth.apiKeyName)
                    .textInputAutocapitalization(.never)
                    .padding(10)
                    .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
                TextField("Key Value", text: $appState.activeDraft.auth.apiKeyValue)
                    .textInputAutocapitalization(.never)
                    .padding(10)
                    .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
                Toggle("Send as Query Parameter", isOn: $appState.activeDraft.auth.apiKeyInQuery)
                    .font(.caption)
            case .oauth2:
                TextField("Token URL", text: $appState.activeDraft.auth.oauthTokenURL)
                    .textInputAutocapitalization(.never)
                    .padding(10)
                    .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
                TextField("Client ID", text: $appState.activeDraft.auth.oauthClientID)
                    .textInputAutocapitalization(.never)
                    .padding(10)
                    .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
                TextField("Access Token", text: $appState.activeDraft.auth.oauthAccessToken)
                    .textInputAutocapitalization(.never)
                    .padding(10)
                    .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private func sendRequest() async {
        isSending = true
        let result = await appState.executeDraft(appState.activeDraft, logToTraffic: true)
        lastResponse = result
        isSending = false
    }
}

private struct SaveToCollectionSheet: View {
    let draft: APIRequestDraft
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var name: String = ""
    @State private var selectedColID: UUID?

    var body: some View {
        NavigationStack {
            Form {
                TextField("Request Name", text: $name)
                Picker("Collection", selection: $selectedColID) {
                    ForEach(appState.collections) { col in
                        Text(col.name).tag(Optional(col.id))
                    }
                }
            }
            .navigationTitle("Save Request")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var copy = draft
                        copy.id = UUID()
                        copy.name = name.isEmpty ? "\(draft.method) Request" : name
                        if let colID = selectedColID,
                           let idx = appState.collections.firstIndex(where: { $0.id == colID }) {
                            appState.collections[idx].requests.append(copy)
                            appState.persistCollections()
                            appState.showToast("Saved to \(appState.collections[idx].name)")
                        }
                        dismiss()
                    }
                }
            }
            .onAppear {
                name = draft.name
                selectedColID = appState.collections.first?.id
            }
        }
    }
}
