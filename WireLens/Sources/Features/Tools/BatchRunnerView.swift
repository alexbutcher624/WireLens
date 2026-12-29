import SwiftUI

/// Generic parameterized QA batch request runner.
/// Replaces placeholders marked with §value§ using user-supplied values or numeric ranges.
struct BatchRunnerView: View {
    @EnvironmentObject var appState: AppState

    enum InputSource: String, CaseIterable, Identifiable {
        case list = "Custom List"
        case range = "Numeric Range"
        var id: String { rawValue }
    }

    @State private var method = "GET"
    @State private var urlTemplate = "https://httpbin.org/status/§code§"
    @State private var inputSource: InputSource = .list
    @State private var customValues = "200\n201\n404\n500"
    @State private var rangeStart = 1
    @State private var rangeEnd = 10
    @State private var delayMs = 100
    @State private var isRunning = false
    @State private var progress: Double = 0
    @State private var results: [BatchRunResult] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                WLCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Use §token§ as the placeholder in your URL template to run parameterized QA tests against your own endpoints.")
                            .font(.caption)
                            .foregroundColor(WLTheme.textSecondary)

                        HStack {
                            Menu {
                                ForEach(["GET", "POST", "PUT", "DELETE", "HEAD"], id: \.self) { m in
                                    Button(m) { method = m }
                                }
                            } label: {
                                MethodBadge(method: method)
                            }
                            TextField("https://api.example.com/items/§id§", text: $urlTemplate)
                                .font(.system(.caption, design: .monospaced))
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }

                        Picker("Values", selection: $inputSource) {
                            ForEach(InputSource.allCases) { src in
                                Text(src.rawValue).tag(src)
                            }
                        }
                        .pickerStyle(.segmented)

                        if inputSource == .list {
                            TextEditor(text: $customValues)
                                .font(.system(.caption, design: .monospaced))
                                .frame(minHeight: 90)
                                .padding(6)
                                .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        } else {
                            HStack {
                                Stepper("From: \(rangeStart)", value: $rangeStart, in: 0...9999)
                                Stepper("To: \(rangeEnd)", value: $rangeEnd, in: rangeStart...10000)
                            }
                            .font(.caption)
                        }

                        Stepper("Delay between requests: \(delayMs) ms", value: $delayMs, in: 0...2000, step: 50)
                            .font(.caption)

                        Button {
                            Task { await runBatch() }
                        } label: {
                            HStack {
                                if isRunning { ProgressView().tint(.white).scaleEffect(0.8) }
                                Image(systemName: isRunning ? "hourglass" : "play.fill")
                                Text(isRunning ? "Running…" : "Start Batch Run")
                                    .fontWeight(.bold)
                            }
                            .font(.subheadline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(WLTheme.brandGradient, in: RoundedRectangle(cornerRadius: 10))
                        }
                        .disabled(isRunning)

                        if isRunning {
                            ProgressView(value: progress)
                                .tint(WLTheme.accent)
                        }
                    }
                }

                if !results.isEmpty {
                    WLCard {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("RESULTS (\(results.count))")
                                    .font(.caption2.weight(.bold))
                                    .foregroundColor(WLTheme.textTertiary)
                                Spacer()
                                Button("Copy CSV") {
                                    let header = "index,input,status,length,duration_ms"
                                    let rows = results.map { "\($0.index),\($0.inputValue),\($0.statusCode ?? 0),\($0.responseLength),\(Int($0.durationMs))" }
                                    UIPasteboard.general.string = ([header] + rows).joined(separator: "\n")
                                    appState.showToast("Copied CSV results")
                                }
                                .font(.caption2.weight(.semibold))
                            }

                            ForEach(results) { row in
                                HStack(spacing: 10) {
                                    Text("#\(row.index)")
                                        .font(.system(.caption2, design: .monospaced))
                                        .foregroundColor(WLTheme.textTertiary)
                                        .frame(width: 28, alignment: .leading)
                                    Text(row.inputValue)
                                        .font(.system(.caption, design: .monospaced).weight(.semibold))
                                        .lineLimit(1)
                                    Spacer()
                                    StatusBadge(code: row.statusCode, state: row.errorMessage == nil ? .completed : .failed)
                                    Text("\(row.responseLength)B")
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundColor(WLTheme.textSecondary)
                                        .frame(width: 52, alignment: .trailing)
                                    Text(String(format: "%.0fms", row.durationMs))
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundColor(WLTheme.textTertiary)
                                        .frame(width: 44, alignment: .trailing)
                                }
                                .padding(.vertical, 3)
                                Divider().opacity(0.35)
                            }
                        }
                    }
                }
            }
            .padding()
        }
        .background(WLTheme.canvas)
        .navigationTitle("Batch Runner")
    }

    private func runBatch() async {
        let values: [String]
        if inputSource == .list {
            values = customValues.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
        } else {
            let cappedEnd = min(rangeEnd, rangeStart + 99)
            values = (rangeStart...cappedEnd).map(String.init)
        }
        guard !values.isEmpty else { return }

        isRunning = true
        results = []
        progress = 0

        for (idx, val) in values.enumerated() {
            let resolved = replacePlaceholder(in: urlTemplate, with: val)
            let draft = APIRequestDraft(name: "Batch #\(idx + 1)", method: method, url: resolved)
            let flow = await appState.executeDraft(draft, logToTraffic: false)
            results.append(BatchRunResult(
                index: idx + 1,
                inputValue: val,
                resolvedURL: resolved,
                statusCode: flow.statusCode,
                responseLength: flow.responseBody.count,
                durationMs: flow.timing.totalMs,
                errorMessage: flow.errorMessage,
                flow: flow
            ))
            progress = Double(idx + 1) / Double(values.count)
            if delayMs > 0 && idx < values.count - 1 {
                try? await Task.sleep(nanoseconds: UInt64(delayMs) * 1_000_000)
            }
        }
        isRunning = false
    }

    private func replacePlaceholder(in template: String, with value: String) -> String {
        if let regex = try? NSRegularExpression(pattern: "§[^§]*§") {
            let range = NSRange(template.startIndex..., in: template)
            if regex.firstMatch(in: template, range: range) != nil {
                return regex.stringByReplacingMatches(in: template, range: range, withTemplate: value)
            }
        }
        return template + value
    }
}
