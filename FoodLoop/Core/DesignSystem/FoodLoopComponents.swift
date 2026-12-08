import SwiftUI

/// FoodLoop brand emblem (circular green arrow + leaf) matching PDF visual identity.
public struct FoodLoopBrandMark: View {
    var size: CGFloat = 44

    public init(size: CGFloat = 44) {
        self.size = size
    }

    public var body: some View {
        FoodLoopVectorLogo(size: size, animateEntrance: false)
    }
}

/// Official status & offer labels (PDF Page 5).
/// Always pairs icon + text + color for accessibility.
public enum FoodLoopBadgeKind {
    case free
    case discounted(percentOff: Int?)
    case available
    case reserved
    case completed
    case expired
    case soldOut
    case paused
    case cancelled
    case verifiedPartner

    @MainActor
    var title: String {
        switch self {
        case .free: return FL.t("แจกฟรี", "Free")
        case .discounted(let pct):
            if let pct, pct > 0 { return FL.t("ลด \(pct)%", "-\(pct)%") }
            return FL.t("ราคาพิเศษ", "Deal")
        case .available: return FL.t("เปิดรับ", "Open")
        case .reserved: return FL.t("รอรับ", "Pending")
        case .completed: return FL.t("รับแล้ว", "Picked Up")
        case .expired: return FL.t("หมดเวลา", "Expired")
        case .soldOut: return FL.t("หมดแล้ว", "Sold Out")
        case .paused: return FL.t("หยุดชั่วคราว", "Paused")
        case .cancelled: return FL.t("ยกเลิกแล้ว", "Cancelled")
        case .verifiedPartner: return FL.t("ร้านค้าพันธมิตร", "Verified Partner")
        }
    }

    var systemImage: String {
        switch self {
        case .free: return "gift.fill"
        case .discounted: return "tag.fill"
        case .available: return "checkmark.circle.fill"
        case .reserved: return "clock.fill"
        case .completed: return "checkmark.seal.fill"
        case .expired: return "hourglass.bottomhalf.filled"
        case .soldOut: return "nosign"
        case .paused: return "pause.circle.fill"
        case .cancelled: return "xmark.circle.fill"
        case .verifiedPartner: return "checkmark.shield.fill"
        }
    }

    var foreground: Color {
        switch self {
        case .free, .available, .completed: return .white
        case .discounted: return .white
        case .reserved: return FoodLoopColors.accentDeep
        case .expired, .soldOut, .paused: return FoodLoopColors.mutedInk
        case .cancelled: return FoodLoopColors.danger
        case .verifiedPartner: return FoodLoopColors.forest
        }
    }

    var background: Color {
        switch self {
        case .free, .available: return FoodLoopColors.leaf
        case .completed: return FoodLoopColors.forest
        case .discounted: return FoodLoopColors.coralFlash
        case .reserved: return FoodLoopColors.cream
        case .expired, .soldOut, .paused: return FoodLoopColors.mutedSurface
        case .cancelled: return FoodLoopColors.dangerSurface
        case .verifiedPartner: return FoodLoopColors.mint
        }
    }

    var usesFlashGradient: Bool {
        if case .discounted = self { return true }
        return false
    }
}

public struct FoodLoopBadge: View {
    let kind: FoodLoopBadgeKind
    var compact: Bool = false

    public init(_ kind: FoodLoopBadgeKind, compact: Bool = false) {
        self.kind = kind
        self.compact = compact
    }

    public var body: some View {
        HStack(spacing: 4) {
            Image(systemName: kind.systemImage)
                .font(compact ? .caption2.weight(.semibold) : .caption.weight(.semibold))
            Text(kind.title)
                .font(compact ? .caption2.weight(.bold) : .caption.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.84)
        }
        .fixedSize()
        .foregroundStyle(kind.foreground)
        .padding(.horizontal, compact ? 8 : 10)
        .padding(.vertical, compact ? 4 : 5)
        .background {
            if kind.usesFlashGradient {
                FoodLoopColors.flashDealGradient
            } else {
                kind.background
            }
        }
        .clipShape(Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(kind.title)
    }
}

public struct FoodLoopPrimaryButton: View {
    let title: String
    var icon: String? = nil
    var tone: Color = FoodLoopColors.leaf
    var isLoading: Bool = false
    var isDisabled: Bool = false
    let action: () -> Void

    public init(
        _ title: String,
        icon: String? = nil,
        tone: Color = FoodLoopColors.leaf,
        isLoading: Bool = false,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.icon = icon
        self.tone = tone
        self.isLoading = isLoading
        self.isDisabled = isDisabled
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView()
                        .tint(.white)
                } else if let icon {
                    Image(systemName: icon)
                        .font(.body.weight(.semibold))
                }
                Text(title)
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.84)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(minHeight: FoodLoopLayout.buttonHeight)
            .padding(.horizontal, 16)
            .background {
                if isDisabled || isLoading {
                    tone.opacity(0.45)
                } else {
                    LinearGradient(
                        colors: [tone.opacity(0.92), tone],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: FoodLoopLayout.controlCornerRadius, style: .continuous))
            .shadow(color: (isDisabled || isLoading) ? .clear : tone.opacity(0.24), radius: 8, y: 4)
        }
        .disabled(isDisabled || isLoading)
    }
}

public struct FoodLoopSecondaryButton: View {
    let title: String
    var icon: String? = nil
    var tint: Color = FoodLoopColors.forest
    let action: () -> Void

    public init(
        _ title: String,
        icon: String? = nil,
        tint: Color = FoodLoopColors.forest,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.icon = icon
        self.tint = tint
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon {
                    Image(systemName: icon)
                        .font(.body.weight(.semibold))
                }
                Text(title)
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.84)
            }
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity)
            .frame(minHeight: FoodLoopLayout.buttonHeight)
            .padding(.horizontal, 16)
            .background(FoodLoopColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: FoodLoopLayout.controlCornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: FoodLoopLayout.controlCornerRadius, style: .continuous)
                    .stroke(tint.opacity(0.45), lineWidth: 1.5)
            )
        }
    }
}

/// Real-world photography food view supporting live Firebase Storage URLs with crisp
/// bundled high-resolution Thai food photography for pilot & offline listings.
public struct FoodListingImageView: View {
    let category: FoodCategory
    let imagePath: String?
    var height: CGFloat = 160

    public init(category: FoodCategory, imagePath: String?, height: CGFloat = 160) {
        self.category = category
        self.imagePath = imagePath
        self.height = height
    }

    private var bundledAssetName: String {
        let lower = (imagePath ?? "").lowercased()
        if lower.contains("khaomangai") { return "FoodKhaoManGai" }
        if lower.contains("mango") { return "FoodMangoStickyRice" }
        if lower.contains("krapow") { return "FoodKrapow" }
        if lower.contains("thaitea") { return "FoodThaiTea" }
        if lower.contains("padthai") { return "FoodPadThai" }
        if lower.contains("croissant") { return "FoodCroissant" }
        if lower.contains("greencurry") { return "FoodGreenCurry" }
        if lower.contains("salad") { return "FoodSaladBowl" }
        if lower.contains("fruit") { return "FoodFruitBox" }
        if lower.contains("bakerybox") { return "FoodBakeryBox" }
        if lower.contains("coffee") || lower.contains("latte") { return "FoodIcedCoffee" }
        if lower.contains("bento") || lower.contains("katsudon") { return "FoodBento" }
        if lower.contains("matcha") { return "FoodMatcha" }
        if lower.contains("noodle") || lower.contains("padseeew") { return "FoodNoodle" }
        if lower.contains("sandwich") || lower.contains("toast") || lower.contains("brunch") { return "FoodSandwich" }
        if lower.contains("cake") || lower.contains("shortcake") { return "FoodCake" }

        switch category {
        case .cookedMeal: return "FoodKrapow"
        case .bakery: return "FoodCroissant"
        case .beverage: return "FoodThaiTea"
        case .freshProduce: return "FoodSaladBowl"
        case .mixedBox: return "FoodBakeryBox"
        }
    }

    public var body: some View {
        GeometryReader { geo in
            Group {
                if let imagePath, let url = URL(string: imagePath), url.scheme?.hasPrefix("http") == true {
                    FoodLoopCachedRemoteImage(url: url, targetSize: geo.size) {
                        Image(bundledAssetName)
                            .resizable()
                            .scaledToFill()
                    }
                } else {
                    Image(bundledAssetName)
                        .resizable()
                        .scaledToFill()
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .frame(height: height)
        .clipped()
    }
}

/// Unified Loading / Empty / Error / Offline state views (Spec 13.2 & PDF Page 5).
public struct FoodLoopStateView: View {
    let icon: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    public init(
        icon: String,
        title: String,
        message: String,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.icon = icon
        self.title = title
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
    }

    public var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(FoodLoopColors.mint)
                    .frame(width: 68, height: 68)
                Image(systemName: icon)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(FoodLoopColors.forest)
            }
            Text(title)
                .font(.headline)
                .foregroundStyle(FoodLoopColors.inkPrimary)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(FoodLoopColors.inkSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(FoodLoopColors.forest)
                    .clipShape(Capsule())
                    .padding(.top, 4)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }
}

public struct OfflineBannerView: View {
    public init() {}

    public var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "wifi.slash")
                .font(.caption.bold())
            Text(FL.t(
                "ไม่มีการเชื่อมต่ออินเทอร์เน็ต — แสดงข้อมูลล่าสุดที่บันทึกไว้ (การจองและสแกน QR ต้องออนไลน์)",
                "Offline — showing cached data (new bookings & QR scanning require internet)"
            ))
                .font(.caption.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(FoodLoopColors.accentDeep)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            FoodLoopColors.cream,
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(FoodLoopColors.accent.opacity(0.28), lineWidth: 1)
        )
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }
}
