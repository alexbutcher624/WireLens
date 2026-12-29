import SwiftUI

struct ComparerView: View {
    @EnvironmentObject var appState: AppState
    @State private var showDiff = true

    private var diffLines: [DiffLine] {
        DiffEngine.diff(lhs: appState.comparerLeftText, rhs: appState.comparerRightText)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Picker("View", selection: $showDiff) {
                    Text("Diff Output").tag(true)
                    Text("Edit Inputs").tag(false)
                }
                .pickerStyle(.segmented)

                if showDiff {
                    let added = diffLines.filter { $0.kind == .added }.count
                    let removed = diffLines.filter { $0.kind == .removed }.count

                    HStack(spacing: 12) {
                        Text("+\(added) added")
                            .font(.system(.caption, design: .monospaced).weight(.bold))
                            .foregroundColor(WLTheme.emerald)
                        Text("-\(removed) removed")
                            .font(.system(.caption, design: .monospaced).weight(.bold))
                            .foregroundColor(WLTheme.rose)
                        Spacer()
                        Button("Swap A/B") {
                            let tmp = appState.comparerLeftText
                            appState.comparerLeftText = appState.comparerRightText
                            appState.comparerRightText = tmp
                        }
                        .font(.caption.weight(.semibold))
                    }

                    WLCard(padding: 8) {
                        ScrollView(.horizontal) {
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(diffLines) { line in
                                    HStack(spacing: 6) {
                                        Text(line.kind.rawValue)
                                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                                            .foregroundColor(color(for: line.kind))
                                            .frame(width: 14)
                                        Text(line.leftLineNumber.map(String.init) ?? "")
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundColor(WLTheme.textTertiary)
                                            .frame(width: 24, alignment: .trailing)
                                        Text(line.rightLineNumber.map(String.init) ?? "")
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundColor(WLTheme.textTertiary)
                                            .frame(width: 24, alignment: .trailing)
                                        Text(line.text.isEmpty ? " " : line.text)
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundColor(WLTheme.textPrimary)
                                            .textSelection(.enabled)
                                    }
                                    .padding(.vertical, 2)
                                    .padding(.horizontal, 6)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(bg(for: line.kind))
                                }
                            }
                        }
                    }
                } else {
                    WLCard {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("ITEM A (\(appState.comparerLeftLabel))")
                                .font(.caption2.weight(.bold))
                                .foregroundColor(WLTheme.textTertiary)
                            TextEditor(text: $appState.comparerLeftText)
                                .font(.system(.caption, design: .monospaced))
                                .frame(minHeight: 150)
                                .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                    }

                    WLCard {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("ITEM B (\(appState.comparerRightLabel))")
                                .font(.caption2.weight(.bold))
                                .foregroundColor(WLTheme.textTertiary)
                            TextEditor(text: $appState.comparerRightText)
                                .font(.system(.caption, design: .monospaced))
                                .frame(minHeight: 150)
                                .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                    }
                }
            }
            .padding()
        }
        .background(WLTheme.canvas)
        .navigationTitle("Comparer")
        .onAppear {
            if appState.comparerLeftText.isEmpty && appState.comparerRightText.isEmpty {
                appState.comparerLeftText = "{\n  \"version\": \"1.0\",\n  \"env\": \"staging\",\n  \"debug\": true\n}"
                appState.comparerRightText = "{\n  \"version\": \"1.1\",\n  \"env\": \"production\",\n  \"debug\": false,\n  \"cdn\": \"edge\"\n}"
            }
        }
    }

    private func color(for kind: DiffLine.Kind) -> Color {
        switch kind {
        case .added: return WLTheme.emerald
        case .removed: return WLTheme.rose
        case .equal: return WLTheme.textTertiary
        }
    }

    private func bg(for kind: DiffLine.Kind) -> Color {
        switch kind {
        case .added: return WLTheme.emerald.opacity(0.14)
        case .removed: return WLTheme.rose.opacity(0.14)
        case .equal: return Color.clear
        }
    }
}
