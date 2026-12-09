import SwiftUI
import UIKit

/// 外观主题模式（跟随系统 / 星云浅境 / 暗夜星卷）
enum AppThemeMode: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: "跟随系统"
        case .light: "星云浅境"
        case .dark: "暗夜星卷"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// 提取自「暗夜星卷」图标的 iOS 品牌视觉色板与渐变体系
enum XueQingTheme {
    // 暗夜星卷深空底色
    static let starryDeep = Color(hex: 0x0B1120)
    static let starrySlate = Color(hex: 0x0F172A)
    static let starryNavy = Color(hex: 0x1E293B)
    static let starryIndigo = Color(hex: 0x1E1B4B)

    // 星云蓝紫主色
    static let nebulaIndigo = Color(hex: 0x4F46E5)
    static let nebulaIndigoLight = Color(hex: 0x818CF8)
    static let nebulaViolet = Color(hex: 0x7C3AED)

    // 三阶数据光谱色（对应图标右侧三根上升阶梯柱）
    static let barSkyStart = Color(hex: 0x38BDF8)
    static let barSkyEnd = Color(hex: 0x0284C7)
    static let barIndigoStart = Color(hex: 0x818CF8)
    static let barIndigoEnd = Color(hex: 0x4F46E5)
    static let barCoralStart = Color(hex: 0xFB7185)
    static let barCoralEnd = Color(hex: 0xE11D48)

    // 辅助语义色
    static let starlightGold = Color(hex: 0xFBBF24)
    static let starlightAmber = Color(hex: 0xF59E0B)
    static let crimsonRed = Color(hex: 0xEF4444)
    static let emeraldGreen = Color(hex: 0x10B981)

    // 动态适配浅色（星云浅境）与深色（暗夜星卷）的语义表面色
    static let pageBackground = Color.adaptive(light: 0xF4F6FB, dark: 0x0B1120)
    static let cardBackground = Color.adaptive(light: 0xFFFFFF, dark: 0x162033)
    static let cardAltBackground = Color.adaptive(light: 0xF8FAFC, dark: 0x1E293B)
    static let subtleBorder = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 148/255, green: 163/255, blue: 184/255, alpha: 0.18)
            : UIColor(red: 226/255, green: 232/255, blue: 240/255, alpha: 1)
    })
    static let chipBackground = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 99/255, green: 102/255, blue: 241/255, alpha: 0.22)
            : UIColor(red: 238/255, green: 242/255, blue: 255/255, alpha: 1)
    })
    static let chipForeground = Color.adaptive(light: 0x4F46E5, dark: 0xA5B4FC)
    static let textPrimary = Color.adaptive(light: 0x0F172A, dark: 0xF8FAFC)
    static let textSecondary = Color.adaptive(light: 0x64748B, dark: 0x94A3B8)

    // 品牌渐变
    static let starryHeroGradient = LinearGradient(
        colors: [starryNavy, starrySlate, starryIndigo],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let primaryActionGradient = LinearGradient(
        colors: [Color(hex: 0x6366F1), nebulaIndigo, Color(hex: 0x2563EB)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let aiMagicGradient = LinearGradient(
        colors: [nebulaIndigo, nebulaViolet, barCoralEnd],
        startPoint: .leading,
        endPoint: .trailing
    )

    static let progressSpectrumGradient = LinearGradient(
        colors: [barSkyStart, barIndigoStart, barCoralStart],
        startPoint: .leading,
        endPoint: .trailing
    )

    static func avatarGradient(for text: String) -> LinearGradient {
        let hash = abs(text.unicodeScalars.reduce(0) { $0 * 31 + Int($1.value) }) % 3
        switch hash {
        case 0:
            return LinearGradient(colors: [barIndigoStart, barIndigoEnd], startPoint: .top, endPoint: .bottom)
        case 1:
            return LinearGradient(colors: [barSkyStart, barSkyEnd], startPoint: .top, endPoint: .bottom)
        default:
            return LinearGradient(colors: [barCoralStart, barCoralEnd], startPoint: .top, endPoint: .bottom)
        }
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }

    static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            let r = CGFloat((hex >> 16) & 0xFF) / 255.0
            let g = CGFloat((hex >> 8) & 0xFF) / 255.0
            let b = CGFloat(hex & 0xFF) / 255.0
            return UIColor(red: r, green: g, blue: b, alpha: 1)
        })
    }
}
