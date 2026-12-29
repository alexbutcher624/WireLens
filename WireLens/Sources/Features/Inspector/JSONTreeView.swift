import SwiftUI

struct JSONTreeView: View {
    let node: JSONTreeNode
    @State private var expandedIDs: Set<String> = ["$"]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            renderNode(node)
        }
        .padding(12)
        .background(WLTheme.codeBackground, in: RoundedRectangle(cornerRadius: 12))
    }

    private func renderNode(_ node: JSONTreeNode) -> AnyView {
        let isExpanded = expandedIDs.contains(node.id)
        switch node.kind {
        case .object(let children):
            return AnyView(
                VStack(alignment: .leading, spacing: 4) {
                    Button {
                        toggle(node.id)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(WLTheme.textTertiary)
                                .frame(width: 12)
                            Text(node.key)
                                .font(.system(.caption, design: .monospaced).weight(.semibold))
                                .foregroundColor(WLTheme.sky)
                            Text("{\(children.count)}")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundColor(WLTheme.textTertiary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(WLTheme.surface, in: RoundedRectangle(cornerRadius: 4))
                        }
                    }
                    .buttonStyle(.plain)

                    if isExpanded {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(children) { child in
                                renderNode(child)
                            }
                        }
                        .padding(.leading, 16)
                        .overlay(alignment: .leading) {
                            Rectangle()
                                .fill(WLTheme.border)
                                .frame(width: 1)
                                .padding(.leading, 5)
                        }
                    }
                }
            )
        case .array(let children):
            return AnyView(
                VStack(alignment: .leading, spacing: 4) {
                    Button {
                        toggle(node.id)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(WLTheme.textTertiary)
                                .frame(width: 12)
                            Text(node.key)
                                .font(.system(.caption, design: .monospaced).weight(.semibold))
                                .foregroundColor(WLTheme.sky)
                            Text("[\(children.count)]")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundColor(WLTheme.violet)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(WLTheme.surface, in: RoundedRectangle(cornerRadius: 4))
                        }
                    }
                    .buttonStyle(.plain)

                    if isExpanded {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(children) { child in
                                renderNode(child)
                            }
                        }
                        .padding(.leading, 16)
                        .overlay(alignment: .leading) {
                            Rectangle()
                                .fill(WLTheme.border)
                                .frame(width: 1)
                                .padding(.leading, 5)
                        }
                    }
                }
            )
        case .string(let value):
            return leafRow(key: node.key, value: "\"\(value)\"", color: WLTheme.emerald, rawCopy: value)
        case .number(let value):
            return leafRow(key: node.key, value: value, color: WLTheme.amber, rawCopy: value)
        case .bool(let value):
            return leafRow(key: node.key, value: value ? "true" : "false", color: WLTheme.violet, rawCopy: "\(value)")
        case .null:
            return leafRow(key: node.key, value: "null", color: WLTheme.textTertiary, rawCopy: "null")
        }
    }

    private func leafRow(key: String, value: String, color: Color, rawCopy: String) -> AnyView {
        AnyView(
            HStack(alignment: .top, spacing: 6) {
                Text(key + ":")
                    .font(.system(.caption, design: .monospaced).weight(.medium))
                    .foregroundColor(WLTheme.sky)
                Text(value)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(color)
                    .textSelection(.enabled)
            }
            .padding(.leading, 18)
            .contextMenu {
                Button {
                    UIPasteboard.general.string = rawCopy
                } label: {
                    Label("Copy Value", systemImage: "doc.on.doc")
                }
                Button {
                    UIPasteboard.general.string = node.id
                } label: {
                    Label("Copy JSONPath", systemImage: "curlybraces")
                }
            }
        )
    }

    private func toggle(_ id: String) {
        withAnimation(.easeInOut(duration: 0.16)) {
            if expandedIDs.contains(id) {
                expandedIDs.remove(id)
            } else {
                expandedIDs.insert(id)
            }
        }
    }
}
