import SwiftUI
import UIKit

// MARK: - Local Custom Avatar Photo Persistence (Per-UID)

@MainActor
@Observable
public final class SeekerAvatarStore {
    public static let shared = SeekerAvatarStore()
    private var cache: [String: UIImage] = [:]
    private var revision: Int = 0

    private init() {}

    public func image(for uid: String) -> UIImage? {
        _ = revision
        if let cached = cache[uid] {
            return cached
        }
        guard let url = fileURL(for: uid),
              let data = try? Data(contentsOf: url),
              let img = UIImage(data: data)
        else { return nil }
        cache[uid] = img
        return img
    }

    public func save(image: UIImage, for uid: String) {
        let resized = resizeSquareIfNeeded(image, maxDimension: 512)
        if let data = resized.jpegData(compressionQuality: 0.8),
           let url = fileURL(for: uid)
        {
            try? FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try? data.write(to: url, options: .atomic)
        }
        cache[uid] = resized
        revision += 1
    }

    public func removeImage(for uid: String) {
        if let url = fileURL(for: uid) {
            try? FileManager.default.removeItem(at: url)
        }
        cache.removeValue(forKey: uid)
        revision += 1
    }

    private func fileURL(for uid: String) -> URL? {
        guard let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            return nil
        }
        let safeUid = uid.filter { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }
        return base
            .appendingPathComponent("FoodLoopAvatars", isDirectory: true)
            .appendingPathComponent("\(safeUid.isEmpty ? "user" : safeUid).jpg")
    }

    private func resizeSquareIfNeeded(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxDimension else { return image }
        let scale = maxDimension / longest
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}

// MARK: - Reusable Seeker Avatar Component

public struct SeekerAvatarBadgeView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let uid: String?
    let preset: SeekerAvatarPreset
    let customImageOverride: UIImage?
    let size: CGFloat
    let isVerified: Bool
    let animateIcon: Bool

    @State private var avatarStore = SeekerAvatarStore.shared
    @State private var iconSpin = false
    @State private var iconBreathe = false
    @State private var sealPulse = false

    public init(
        uid: String?,
        preset: SeekerAvatarPreset = .leaf,
        customImageOverride: UIImage? = nil,
        size: CGFloat = 64,
        isVerified: Bool = false,
        animateIcon: Bool = false
    ) {
        self.uid = uid
        self.preset = preset
        self.customImageOverride = customImageOverride
        self.size = size
        self.isVerified = isVerified
        self.animateIcon = animateIcon
    }

    private var presetGradient: [Color] {
        switch preset {
        case .leaf: return [FoodLoopColors.forestSolid, FoodLoopColors.leaf]
        case .bowl: return [Color(hex: 0x1B7242), Color(hex: 0x4EC273)]
        case .heart: return [Color(hex: 0x1D6F4B), Color(hex: 0x38B580)]
        case .sprout: return [Color(hex: 0x267B3E), Color(hex: 0x73C95B)]
        case .sun: return [Color(hex: 0xB45309), FoodLoopColors.accent]
        case .sparkle: return [Color(hex: 0x145B38), Color(hex: 0xE69538)]
        }
    }

    public var body: some View {
        let displayImage = customImageOverride ?? uid.flatMap { avatarStore.image(for: $0) }
        ZStack(alignment: .bottomTrailing) {
            Group {
                if let uiImage = displayImage {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                } else {
                    ZStack {
                        LinearGradient(
                            colors: presetGradient,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        Image(systemName: preset.systemImage)
                            .font(.system(size: size * 0.42, weight: .bold))
                            .foregroundStyle(.white)
                            .rotationEffect(.degrees(animateIcon && !reduceMotion && preset == .sun && iconSpin ? 360 : 0))
                            .scaleEffect(animateIcon && !reduceMotion && preset != .sun && iconBreathe ? 1.1 : 0.96)
                    }
                }
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay(Circle().stroke(Color.white.opacity(0.92), lineWidth: size >= 64 ? 3 : 2))
            .shadow(color: .black.opacity(0.18), radius: 9, y: 4)

            if isVerified {
                ZStack {
                    if animateIcon && !reduceMotion {
                        Circle()
                            .stroke(Color(hex: 0x7CFF9E).opacity(0.75), lineWidth: 1.5)
                            .frame(width: size * 0.38, height: size * 0.38)
                            .scaleEffect(sealPulse ? 1.38 : 0.95)
                            .opacity(sealPulse ? 0 : 0.85)
                    }
                    Circle()
                        .fill(Color.white)
                        .frame(width: size * 0.34, height: size * 0.34)
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: size * 0.28, weight: .bold))
                        .foregroundStyle(FoodLoopColors.leaf)
                }
                .offset(x: 2, y: 2)
            }
        }
        .onAppear {
            guard animateIcon && !reduceMotion else { return }
            withAnimation(.linear(duration: 18).repeatForever(autoreverses: false)) {
                iconSpin = true
            }
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                iconBreathe = true
            }
            if isVerified {
                withAnimation(.easeOut(duration: 2.0).repeatForever(autoreverses: false)) {
                    sealPulse = true
                }
            }
        }
    }
}

// MARK: - Midnight Botanical / Warm Silk Appearance Mode Switcher Card

public struct AppearanceModeSwitcherCard: View {
    @State private var appearance = FoodLoopAppearanceManager.shared

    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: appearance.mode == .dark ? "moon.stars.fill" : "sun.max.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(appearance.mode == .dark ? FoodLoopColors.marigold : FoodLoopColors.forest)
                VStack(alignment: .leading, spacing: 1) {
                    Text(FL.t("ธีมสีของแอป", "App Appearance"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text(FL.t("รองรับทั้งโหมดสว่าง Warm Silk และโหมดมืด Midnight Botanical", "Supports Warm Silk Light & Midnight Botanical Dark"))
                        .font(.caption2)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                }
            }

            HStack(spacing: 8) {
                modePill(mode: .system, icon: "circle.lefthalf.filled", label: FL.t("ตามเครื่อง", "Auto"))
                modePill(mode: .light, icon: "sun.max.fill", label: FL.t("สว่าง", "Light"))
                modePill(mode: .dark, icon: "moon.stars.fill", label: FL.t("มืด", "Dark"))
            }
        }
        .padding(14)
        .foodLoopCard()
    }

    private func modePill(mode: FoodLoopAppearanceMode, icon: String, label: String) -> some View {
        let isSelected = appearance.mode == mode
        return Button {
            FoodLoopHaptics.selectionTick()
            withAnimation(FoodLoopSpring.snappy) {
                appearance.mode = mode
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.caption2.weight(.bold))
                Text(label)
                    .font(.caption.weight(.bold))
            }
            .foregroundStyle(isSelected ? .white : FoodLoopColors.inkPrimary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background {
                if isSelected {
                    FoodLoopColors.emeraldSignatureGradient
                } else {
                    FoodLoopColors.canvas
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(isSelected ? Color.clear : FoodLoopColors.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
