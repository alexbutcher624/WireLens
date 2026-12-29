import SwiftUI

struct WLCard<Content: View>: View {
    var padding: CGFloat = 14
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .background(WLTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(WLTheme.border, lineWidth: 1)
            )
    }
}

struct MethodBadge: View {
    let method: String

    var body: some View {
        Text(method.uppercased())
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .foregroundColor(WLTheme.methodColor(method))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(WLTheme.methodColor(method).opacity(0.14), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

struct StatusBadge: View {
    let code: Int?
    let state: FlowState

    private var label: String {
        switch state {
        case .blocked: return "BLK"
        case .mocked: return "MOCK"
        case .intercepted: return "PAUSE"
        case .websocket: return "WS"
        case .failed: return "ERR"
        case .pending: return "…"
        case .completed: return code.map(String.init) ?? "—"
        }
    }

    var body: some View {
        let color = WLTheme.statusColor(code: code, state: state)
        Text(label)
            .font(.system(size: 11, weight: .bold, design: .monospaced))
            .foregroundColor(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

struct WLEmptyState: View {
    let icon: String
    let title: String
    let message: String
    var primaryTitle: String?
    var primaryAction: (() -> Void)?
    var secondaryTitle: String?
    var secondaryAction: (() -> Void)?

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(WLTheme.accent.opacity(0.12))
                    .frame(width: 78, height: 78)
                Image(systemName: icon)
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(WLTheme.brandGradient)
            }

            VStack(spacing: 6) {
                Text(title)
                    .font(.title3.weight(.bold))
                    .foregroundColor(WLTheme.textPrimary)
                Text(message)
                    .font(.subheadline)
                    .foregroundColor(WLTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 320)
            }

            if let primaryTitle = primaryTitle, let primaryAction = primaryAction {
                Button(action: primaryAction) {
                    Text(primaryTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 12)
                        .background(WLTheme.brandGradient, in: Capsule())
                }
            }

            if let secondaryTitle = secondaryTitle, let secondaryAction = secondaryAction {
                Button(secondaryTitle, action: secondaryAction)
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(WLTheme.accent)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct KeyValueRow: View {
    let key: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(key)
                .font(.system(.caption, design: .monospaced).weight(.semibold))
                .foregroundColor(WLTheme.accent)
            Text(value)
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(WLTheme.textPrimary)
                .textSelection(.enabled)
        }
        .padding(.vertical, 4)
        .contextMenu {
            Button {
                UIPasteboard.general.string = "\(key): \(value)"
            } label: {
                Label("Copy Header", systemImage: "doc.on.doc")
            }
            Button {
                UIPasteboard.general.string = value
            } label: {
                Label("Copy Value", systemImage: "doc.on.clipboard")
            }
        }
    }
}

struct HeaderListEditor: View {
    @Binding var items: [HTTPHeader]
    var keyPlaceholder: String = "Header name"
    var valuePlaceholder: String = "Value"

    var body: some View {
        VStack(spacing: 8) {
            ForEach($items) { $item in
                HStack(spacing: 8) {
                    Button {
                        item.isEnabled.toggle()
                    } label: {
                        Image(systemName: item.isEnabled ? "checkmark.circle.fill" : "circle")
                            .foregroundColor(item.isEnabled ? WLTheme.accent : WLTheme.textTertiary)
                    }
                    .buttonStyle(.plain)

                    TextField(keyPlaceholder, text: $item.name)
                        .font(.system(.caption, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(8)
                        .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))

                    TextField(valuePlaceholder, text: $item.value)
                        .font(.system(.caption, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(8)
                        .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 8))

                    Button {
                        items.removeAll { $0.id == item.id }
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .foregroundColor(WLTheme.rose.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                }
            }

            Button {
                items.append(HTTPHeader(name: "", value: ""))
            } label: {
                Label("Add Row", systemImage: "plus.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(WLTheme.accent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 2)
        }
    }
}
