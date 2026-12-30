import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32, opacity: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }

    static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255.0,
                green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                blue: CGFloat(hex & 0xFF) / 255.0,
                alpha: 1.0
            )
        })
    }
}

/// WireLens 2.0 Visual System — supports Light, Obsidian Dark, and AMOLED Pure Black.
enum WLTheme {
    static var useAMOLED: Bool = false

    static var canvas: Color {
        if useAMOLED { return Color.black }
        return Color.adaptive(light: 0xF2F5FA, dark: 0x070A10)
    }

    static var surface: Color {
        if useAMOLED { return Color(hex: 0x0C0F14) }
        return Color.adaptive(light: 0xFFFFFF, dark: 0x101722)
    }

    static var surfaceElevated: Color {
        if useAMOLED { return Color(hex: 0x151A22) }
        return Color.adaptive(light: 0xF8FAFC, dark: 0x172030)
    }

    static var codeBackground: Color {
        if useAMOLED { return Color(hex: 0x090C11) }
        return Color.adaptive(light: 0xEEF2F7, dark: 0x0B1018)
    }

    static var border: Color {
        if useAMOLED { return Color(hex: 0x1F2530) }
        return Color.adaptive(light: 0xE2E8F0, dark: 0x1D283A)
    }

    static let textPrimary = Color.adaptive(light: 0x0B1220, dark: 0xF3F6FC)
    static let textSecondary = Color.adaptive(light: 0x475569, dark: 0x94A3B8)
    static let textTertiary = Color.adaptive(light: 0x94A3B8, dark: 0x5E708A)

    static let accent = Color.adaptive(light: 0x0284C7, dark: 0x38BDF8)
    static let accentIndigo = Color.adaptive(light: 0x4F46E5, dark: 0x818CF8)
    static let brandGradient = LinearGradient(
        colors: [Color(hex: 0x0EA5E9), Color(hex: 0x6366F1)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let emerald = Color.adaptive(light: 0x059669, dark: 0x10B981)
    static let sky = Color.adaptive(light: 0x0284C7, dark: 0x38BDF8)
    static let amber = Color.adaptive(light: 0xD97706, dark: 0xF59E0B)
    static let rose = Color.adaptive(light: 0xE11D48, dark: 0xF43F5E)
    static let violet = Color.adaptive(light: 0x7C3AED, dark: 0xA78BFA)
    static let teal = Color.adaptive(light: 0x0D9488, dark: 0x2DD4BF)
    static let orange = Color.adaptive(light: 0xEA580C, dark: 0xFB923C)

    static func statusColor(code: Int?, state: FlowState = .completed) -> Color {
        switch state {
        case .blocked: return rose
        case .mocked: return teal
        case .intercepted: return orange
        case .websocket: return violet
        case .failed: return rose
        case .pending: return textTertiary
        case .completed:
            guard let code = code else { return textTertiary }
            switch code {
            case 100..<200: return violet
            case 200..<300: return emerald
            case 300..<400: return sky
            case 400..<500: return amber
            case 500..<600: return rose
            default: return textSecondary
            }
        }
    }

    static func methodColor(_ method: String) -> Color {
        switch method.uppercased() {
        case "GET": return emerald
        case "POST": return sky
        case "PUT": return amber
        case "PATCH": return orange
        case "DELETE": return rose
        case "CONNECT", "WS": return violet
        default: return textSecondary
        }
    }
}

enum ByteFormat {
    static func human(_ bytes: Int) -> String {
        if bytes < 1024 { return "\(bytes) B" }
        let kb = Double(bytes) / 1024.0
        if kb < 1024 { return String(format: "%.1f KB", kb) }
        return String(format: "%.2f MB", kb / 1024.0)
    }
}

enum Haptics {
    static func light() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
    static func medium() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}
