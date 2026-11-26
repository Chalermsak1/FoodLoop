import SwiftUI

/// Official FoodLoop Design System tokens locked strictly to
/// UX/UI Concept Pack v1.0 (Page 5 — Color Palette & UI Principles).
public enum FoodLoopColors {
    /// Forest `#176B3A` — Primary dark brand green (headers, Merchant CTAs, active sidebar, verified badges)
    public static let forest = Color(hex: 0x176B3A)

    /// Leaf `#35A853` — Primary action green (Seeker CTAs, FREE badges, success checkmarks)
    public static let leaf = Color(hex: 0x35A853)

    /// Mint `#E8F5E9` — Soft green surface tint (icon circles, trust callouts, active chip tints)
    public static let mint = Color(hex: 0xE8F5E9)

    /// Cream `#FFF5E8` — Warm surface tint (Discover hero card, pay-at-pickup notice background)
    public static let cream = Color(hex: 0xFFF5E8)

    /// Accent `#FFAD5C` — Warm amber/orange (DISCOUNTED tags, reserved badges, warning highlights)
    public static let accent = Color(hex: 0xFFAD5C)

    /// Darker accent text for accessible contrast on Cream / light backgrounds
    public static let accentDeep = Color(hex: 0xB85600)

    /// App canvas surface
    public static let canvas = Color(hex: 0xF5F8F6)

    /// Elevated card surface
    public static let surface = Color.white

    /// High-contrast primary ink
    public static let inkPrimary = Color(hex: 0x132419)

    /// Muted secondary ink
    public static let inkSecondary = Color(hex: 0x54675C)

    /// Subtle hairline border
    public static let border = Color(hex: 0xE1EBE4)

    /// Semantic error/destructive tones
    public static let danger = Color(hex: 0xC62828)
    public static let dangerSurface = Color(hex: 0xFDECEA)

    /// Semantic neutral / expired badge tones
    public static let mutedSurface = Color(hex: 0xEDF1EE)
    public static let mutedInk = Color(hex: 0x5C6B62)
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
}

public struct FoodLoopCardModifier: ViewModifier {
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
            .shadow(color: Color.black.opacity(0.05), radius: 10, x: 0, y: 4)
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
