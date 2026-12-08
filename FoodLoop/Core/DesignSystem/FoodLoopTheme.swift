import SwiftUI
import UIKit

/// User-selectable color appearance preference (System automatic, Warm Silk Light, or Midnight Botanical Dark).
public enum FoodLoopAppearanceMode: String, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

@MainActor
@Observable
public final class FoodLoopAppearanceManager {
    public static let shared = FoodLoopAppearanceManager()
    private static let storageKey = "com.foodloop.appearance.mode.v1"

    public var mode: FoodLoopAppearanceMode {
        didSet {
            UserDefaults.standard.set(mode.rawValue, forKey: Self.storageKey)
        }
    }

    public var effectiveColorScheme: ColorScheme? {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--force-dark-mode") {
            return .dark
        }
        if ProcessInfo.processInfo.arguments.contains("--force-light-mode") {
            return .light
        }
        #endif
        return mode.colorScheme
    }

    private init() {
        if let raw = UserDefaults.standard.string(forKey: Self.storageKey),
           let saved = FoodLoopAppearanceMode(rawValue: raw) {
            self.mode = saved
        } else {
            self.mode = .system
        }
    }
}

/// Official FoodLoop Design System tokens — Adaptive Bangkok Botanical Warmth Palette:
/// Light: Warm Silk Cream (`#FAF7F0`) · Rich Jade Emerald · Sunlit Marigold · Coral Flash.
/// Dark: Midnight Botanical Pine (`#0B1510`) · Deep Jade Slate (`#13231A`) · Luminous Mint & Gold.
public enum FoodLoopColors {
    /// Rich Botanical Jade — Adapts subtly brighter in Dark Mode so green ink/icons stay crisp
    public static let forest = Color.adaptive(lightHex: 0x0E623B, darkHex: 0x26B36E)

    /// Deep Botanical Anchor `#073D24` — Deep emerald for hero cards & gradient anchors
    public static let forestDeep = Color(hex: 0x073D24)

    /// Rich Solid Brand Emerald `#0E623B` — Constant brand emerald for primary button fills with white text
    public static let forestSolid = Color(hex: 0x0E623B)

    /// Luminous Matcha-Jade `#168A52` — High-energy emerald highlight for gradients & active pills
    public static let forestBright = Color(hex: 0x168A52)

    /// Fresh Leaf — Vibrant Seeker action green (FREE badges, success checkmarks, eco progress)
    public static let leaf = Color.adaptive(lightHex: 0x1EA65B, darkHex: 0x34C97A)

    /// Botanical Dew — Soft fresh green tint (Light `#E5F5EC` ↔ Dark `#153324`)
    public static let mint = Color.adaptive(lightHex: 0xE5F5EC, darkHex: 0x153324)

    /// Sunlit Custard Cream — Warm appetizing highlight tint (Light `#FFF4DD` ↔ Dark `#2D2312`)
    public static let cream = Color.adaptive(lightHex: 0xFFF4DD, darkHex: 0x2D2312)

    /// Bangkok Marigold Gold `#F59E0B` — Warm golden accent (streaks, Eco-Rank rewards, savings, VIP badges)
    public static let marigold = Color(hex: 0xF59E0B)

    /// Rich Honey Amber `#EA8C15` — Warm amber/orange accent (DISCOUNTED tags, reserved badges)
    public static let accent = Color(hex: 0xEA8C15)

    /// Deep Caramel Amber — High-contrast warm amber text (Light `#B45309` ↔ Dark `#FBBF24`)
    public static let accentDeep = Color.adaptive(lightHex: 0xB45309, darkHex: 0xFBBF24)

    /// Appetizing Coral Flash `#E5482D` — Closing-hour flash countdowns, high markdowns & low stock
    public static let coralFlash = Color(hex: 0xE5482D)

    /// Soft Warm Coral Surface (Light `#FFF0EC` ↔ Dark `#331B17`)
    public static let coralSurface = Color.adaptive(lightHex: 0xFFF0EC, darkHex: 0x331B17)

    /// Adaptive Main Canvas (Light: Warm Porcelain Silk `#FAF7F0` ↔ Dark: Midnight Botanical Pine `#0B1510`)
    public static let canvas = Color.adaptive(lightHex: 0xFAF7F0, darkHex: 0x0B1510)

    /// Adaptive Elevated Card Surface (Light: `#FFFFFF` ↔ Dark: Deep Jade Slate `#13231A`)
    public static let surface = Color.adaptive(lightHex: 0xFFFFFF, darkHex: 0x13231A)

    /// Adaptive Secondary Elevated Surface (Light: `#F5F3EC` ↔ Dark: `#192D22`)
    public static let surfaceElevated = Color.adaptive(lightHex: 0xF5F3EC, darkHex: 0x192D22)

    /// Adaptive High-Contrast Primary Ink (Light `#14241B` ↔ Dark `#ECF5EF`)
    public static let inkPrimary = Color.adaptive(lightHex: 0x14241B, darkHex: 0xECF5EF)

    /// Adaptive Refined Botanical Slate Secondary Ink (Light `#52645A` ↔ Dark `#9BB3A5`)
    public static let inkSecondary = Color.adaptive(lightHex: 0x52645A, darkHex: 0x9BB3A5)

    /// Adaptive Sand-Sage Hairline Border (Light `#E6E4DA` ↔ Dark `#243D30`)
    public static let border = Color.adaptive(lightHex: 0xE6E4DA, darkHex: 0x243D30)

    /// Adaptive Semantic Error/Destructive Tones
    public static let danger = Color.adaptive(lightHex: 0xC62828, darkHex: 0xF87171)
    public static let dangerSurface = Color.adaptive(lightHex: 0xFDECEA, darkHex: 0x361717)

    /// Adaptive Semantic Neutral / Expired Badge Tones
    public static let mutedSurface = Color.adaptive(lightHex: 0xEFECE4, darkHex: 0x1A2B22)
    public static let mutedInk = Color.adaptive(lightHex: 0x626F66, darkHex: 0x8EA598)

    // MARK: - Signature Brand Gradients

    /// Signature Bangkok Emerald gradient for primary brand surfaces, Hero CTAs, and Merchant cards
    public static var emeraldSignatureGradient: LinearGradient {
        LinearGradient(
            colors: [forestBright, forestSolid, forestDeep],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    /// Vibrant Coral-to-Marigold gradient for Flash Discounts & Urgency badges
    public static var flashDealGradient: LinearGradient {
        LinearGradient(
            colors: [coralFlash, Color(hex: 0xF27121)],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    /// Warm Sunlit Marigold gradient for Streaks, Rewards & Mystery Gift Boxes
    public static var marigoldGoldGradient: LinearGradient {
        LinearGradient(
            colors: [Color(hex: 0xFBBF24), Color(hex: 0xE68A00)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    /// Adaptive atmospheric header wash for Discover & Home screens
    public static var topAtmosphereGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color.adaptive(lightHex: 0xEFF7F1, darkHex: 0x10241A),
                canvas
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

public enum FoodLoopLayout {
    public static let cardCornerRadius: CGFloat = 18
    public static let sheetCornerRadius: CGFloat = 26
    public static let controlCornerRadius: CGFloat = 14
    public static let buttonHeight: CGFloat = 52
    public static let horizontalPadding: CGFloat = 16
}

/// Clean, editorial single-line typography discipline across FoodLoop.
/// Eliminates orphan line breaks and ensures calm visual rhythm in both Thai and English.
public enum FoodLoopTypography {
    public static func displayTitle(size: CGFloat = 21, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    public static func sectionHeading(size: CGFloat = 17, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    public static func cardTitle(size: CGFloat = 15, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    public static func metaLine(size: CGFloat = 12.5, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .default)
    }
}

public extension View {
    /// Enforces a crisp, single-line editorial headline that scales subtly instead of wrapping onto awkward orphan lines.
    func flSingleLineTitle(size: CGFloat = 21, weight: Font.Weight = .bold, minScale: CGFloat = 0.72) -> some View {
        self
            .font(FoodLoopTypography.displayTitle(size: size, weight: weight))
            .tracking(-0.25)
            .lineLimit(1)
            .minimumScaleFactor(minScale)
            .allowsTightening(true)
    }

    /// Clean single-line section title across feeds, sheets, and dashboards.
    func flSingleLineHeading(size: CGFloat = 17, weight: Font.Weight = .semibold, minScale: CGFloat = 0.82) -> some View {
        self
            .font(FoodLoopTypography.sectionHeading(size: size, weight: weight))
            .tracking(-0.15)
            .lineLimit(1)
            .minimumScaleFactor(minScale)
            .allowsTightening(true)
    }

    /// Clean single-line card or list item title.
    func flSingleLineCardTitle(size: CGFloat = 15, weight: Font.Weight = .semibold, minScale: CGFloat = 0.82) -> some View {
        self
            .font(FoodLoopTypography.cardTitle(size: size, weight: weight))
            .lineLimit(1)
            .minimumScaleFactor(minScale)
            .allowsTightening(true)
    }

    /// Clean single-line secondary metadata strip (dot-separated info without bulky badges).
    func flSingleLineMeta(size: CGFloat = 12.5, weight: Font.Weight = .regular, minScale: CGFloat = 0.84) -> some View {
        self
            .font(FoodLoopTypography.metaLine(size: size, weight: weight))
            .lineLimit(1)
            .minimumScaleFactor(minScale)
            .allowsTightening(true)
    }
}

public extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }

    static func adaptive(lightHex: UInt32, darkHex: UInt32, alpha: Double = 1.0) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? darkHex : lightHex
            let r = CGFloat((hex >> 16) & 0xFF) / 255.0
            let g = CGFloat((hex >> 8) & 0xFF) / 255.0
            let b = CGFloat(hex & 0xFF) / 255.0
            return UIColor(red: r, green: g, blue: b, alpha: CGFloat(alpha))
        })
    }
}

public struct FoodLoopCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var backgroundColor: Color = FoodLoopColors.surface
    var cornerRadius: CGFloat = FoodLoopLayout.cardCornerRadius
    var hasBorder: Bool = true

    public func body(content: Content) -> some View {
        content
            .background(backgroundColor)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(hasBorder ? FoodLoopColors.border : .clear, lineWidth: 1)
            )
            .shadow(
                color: colorScheme == .dark ? Color.black.opacity(0.32) : FoodLoopColors.forestDeep.opacity(0.06),
                radius: colorScheme == .dark ? 14 : 12,
                x: 0,
                y: 5
            )
    }
}

public extension View {
    func foodLoopCard(
        background: Color = FoodLoopColors.surface,
        cornerRadius: CGFloat = FoodLoopLayout.cardCornerRadius,
        bordered: Bool = true
    ) -> some View {
        modifier(FoodLoopCardModifier(backgroundColor: background, cornerRadius: cornerRadius, hasBorder: bordered))
    }
}
