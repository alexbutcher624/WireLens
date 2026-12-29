import SwiftUI

struct DecoderView: View {
    @EnvironmentObject var appState: AppState
    @State private var selectedTransform: TransformType = .base64Decode
    @State private var output: String = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                WLCard {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("INPUT")
                                .font(.caption2.weight(.bold))
                                .foregroundColor(WLTheme.textTertiary)
                            Spacer()
                            Button("Paste") {
                                appState.decoderInput = UIPasteboard.general.string ?? ""
                            }
                            .font(.caption2.weight(.semibold))
                            Button("Clear") {
                                appState.decoderInput = ""
                                output = ""
                            }
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(WLTheme.rose)
                        }
                        TextEditor(text: $appState.decoderInput)
                            .font(.system(.caption, design: .monospaced))
                            .frame(minHeight: 120)
                            .padding(6)
                            .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                }

                WLCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("TRANSFORM")
                            .font(.caption2.weight(.bold))
                            .foregroundColor(WLTheme.textTertiary)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], spacing: 8) {
                            ForEach(TransformType.allCases) { type in
                                Button {
                                    selectedTransform = type
                                    output = EncoderDecoder.transform(appState.decoderInput, using: type)
                                } label: {
                                    Text(type.rawValue)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundColor(selectedTransform == type ? .white : WLTheme.textPrimary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 9)
                                        .background(
                                            selectedTransform == type
                                                ? AnyShapeStyle(WLTheme.brandGradient)
                                                : AnyShapeStyle(WLTheme.codeBackground),
                                            in: RoundedRectangle(cornerRadius: 8)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                WLCard {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("OUTPUT (\(selectedTransform.rawValue))")
                                .font(.caption2.weight(.bold))
                                .foregroundColor(WLTheme.textTertiary)
                            Spacer()
                            Button("Use as Input") {
                                appState.decoderInput = output
                            }
                            .font(.caption2.weight(.semibold))
                            Button("Copy") {
                                UIPasteboard.general.string = output
                                appState.showToast("Copied output")
                            }
                            .font(.caption2.weight(.semibold))
                        }

                        ScrollView(.horizontal) {
                            Text(output.isEmpty ? "Tap any transform above to process input." : output)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(output.isEmpty ? WLTheme.textTertiary : WLTheme.textPrimary)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(10)
                        .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
            .padding()
        }
        .background(WLTheme.canvas)
        .navigationTitle("Decoder")
    }
}
