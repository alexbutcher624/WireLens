import SwiftUI

struct BreakpointEditorSheet: View {
    let breakpoint: PendingBreakpoint
    @EnvironmentObject var coordinator: BreakpointCoordinator

    @State private var method: String = ""
    @State private var statusCodeText: String = "200"
    @State private var headers: [HTTPHeader] = []
    @State private var bodyText: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text(breakpoint.phase.rawValue)
                            .font(.caption.weight(.bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(WLTheme.orange, in: Capsule())
                        Text(breakpoint.flow.urlString)
                            .font(.system(.caption, design: .monospaced))
                            .lineLimit(2)
                    }
                }

                if breakpoint.phase == .request {
                    Section("Method") {
                        Picker("HTTP Method", selection: $method) {
                            ForEach(["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"], id: \.self) {
                                Text($0).tag($0)
                            }
                        }
                    }
                } else {
                    Section("Status Code") {
                        TextField("200", text: $statusCodeText)
                            .keyboardType(.numberPad)
                            .font(.system(.body, design: .monospaced))
                    }
                }

                Section("Headers") {
                    HeaderListEditor(items: $headers)
                }

                Section("Body") {
                    TextEditor(text: $bodyText)
                        .font(.system(.caption, design: .monospaced))
                        .frame(minHeight: 160)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .navigationTitle("Intercepted \(breakpoint.phase.rawValue)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Drop", role: .destructive) {
                        coordinator.dropBreakpoint(id: breakpoint.id)
                    }
                    .foregroundColor(WLTheme.rose)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Continue") {
                        var updated = breakpoint.flow
                        if breakpoint.phase == .request {
                            updated.method = method
                            updated.requestHeaders = headers
                            updated.requestBody = Data(bodyText.utf8)
                        } else {
                            updated.statusCode = Int(statusCodeText) ?? updated.statusCode
                            updated.responseHeaders = headers
                            updated.responseBody = Data(bodyText.utf8)
                        }
                        coordinator.continueBreakpoint(id: breakpoint.id, updatedFlow: updated)
                    }
                    .fontWeight(.bold)
                }
            }
            .onAppear {
                method = breakpoint.flow.method
                statusCodeText = "\(breakpoint.flow.statusCode ?? 200)"
                headers = breakpoint.phase == .request ? breakpoint.flow.requestHeaders : breakpoint.flow.responseHeaders
                bodyText = breakpoint.phase == .request ? breakpoint.flow.requestBodyString : breakpoint.flow.responseBodyString
            }
        }
        .interactiveDismissDisabled()
    }
}
