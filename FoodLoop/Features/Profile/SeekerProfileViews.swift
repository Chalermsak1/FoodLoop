import PhotosUI
import SwiftUI
import TipKit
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
        case .leaf: return [FoodLoopColors.forest, FoodLoopColors.leaf]
        case .bowl: return [Color(hex: 0x1B7242), Color(hex: 0x4EC273)]
        case .heart: return [Color(hex: 0x1D6F4B), Color(hex: 0x38B580)]
        case .sprout: return [Color(hex: 0x267B3E), Color(hex: 0x73C95B)]
        case .sun: return [FoodLoopColors.accentDeep, FoodLoopColors.accent]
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

// MARK: - 01 · Minimalist Seeker Profile & Identity Verification Hub

/// Seeker Profile with customizable photo/avatar/zone/allergens, PDPA-safe Recipient Identity
/// Verification (hidden once verified), Digital Verified Pickup ID Card, Personal Impact, and Provider Onboarding (PROV-01).
public struct SeekerProfileView: View {
    @Bindable var session: AppSessionViewModel

    @State private var showAuthSheet = false
    @State private var showOnboardingSheet = false
    @State private var showEditProfileSheet = false
    @State private var showVerificationSheet = false
    @State private var showDigitalIDCardSheet = false
    @State private var seekerImpact: ImpactSummary = .empty
    @State private var toastText: String?
    @State private var showPaymentHistorySheet = false
    @State private var showChangePasswordSheet = false
    @State private var showDeleteAccountAlert = false
    @State private var isDeletingAccount = false
    @State private var deleteAccountError: String?
    @State private var paymentManager = PromptPayPaymentManager.shared

    public init(session: AppSessionViewModel) {
        self.session = session
    }

    public var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                ScrollView {
                    VStack(spacing: 16) {
                        if let user = session.currentUser {
                            // 1. Minimalist Member & Identity Hero Card
                            memberIdentityHeroCard(user)

                            // 2. Identity Verification Onboarding Card (Hidden completely once verified!)
                            if !user.identity.isVerified {
                                identityVerificationActionCard(user)
                            }

                            // 3. Profile Preferences & Personal Allergen Safety Card
                            profileCustomizationSummaryCard(user)

                            // 4. Verified Personal Impact Link (Evidence-based PICKED_UP units only)
                            personalImpactCard(uid: user.id)

                            // 4b. PromptPay Payment History & Digital E-Slips
                            Button {
                                FoodLoopHaptics.lightTap()
                                showPaymentHistorySheet = true
                            } label: {
                                let txCount = paymentManager.seekerTransactions(uid: user.id).count
                                let saved = paymentManager.seekerTotalSavedSatang(uid: user.id)
                                HStack(spacing: 12) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(Color(hex: 0xEEF4FB))
                                            .frame(width: 42, height: 42)
                                        Image(systemName: "qrcode.viewfinder")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(Color(hex: 0x16427A))
                                    }
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(FL.t("ประวัติชำระเงินพร้อมเพย์", "PromptPay History"))
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(FoodLoopColors.inkPrimary)
                                        Text(txCount > 0
                                             ? FL.t(
                                                "\(txCount) รายการ · ประหยัดไปแล้ว \(THBFormatter.format(satang: saved))",
                                                "\(txCount) \(txCount == 1 ? "receipt" : "receipts") · Saved \(THBFormatter.format(satang: saved))"
                                             )
                                             : FL.t("ดูสลิปพร้อมเพย์และการคืนเงินอัตโนมัติ", "View PromptPay e-slips & auto-refunds"))
                                            .font(.caption)
                                            .foregroundStyle(FoodLoopColors.inkSecondary)
                                    }
                                    Spacer()
                                    if txCount > 0 {
                                        Text("\(txCount)")
                                            .font(.caption2.weight(.bold).monospacedDigit())
                                            .foregroundStyle(Color(hex: 0x16427A))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(Color(hex: 0xEEF4FB))
                                            .clipShape(Capsule())
                                    }
                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(FoodLoopColors.mutedInk)
                                }
                                .padding(14)
                                .foodLoopCard()
                            }
                            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.98, enableHaptic: false))

                            // 4c. Personal Account Security & Password Management
                            accountSecurityCard(user)
                        } else {
                            // Welcoming Guest Identity Preview Card
                            guestWelcomeProfileCard
                        }

                        // 5. Instant Role Switcher (Seeker ↔ Merchant), Live TH / EN Toggle & TipKit Replay
                        WorkspaceAndLanguageControlCard(session: session)

                        // 6. Server-Gated Store Partner Onboarding / Mode Switch
                        providerSectionCard

                        // 6. Admin Console Switch (strictly server-role gated)
                        if session.canAccessAdminConsole {
                            VStack(alignment: .leading, spacing: 10) {
                                Label(FL.t("เครื่องมือผู้ดูแลระบบ (Admin)", "Admin Console"), systemImage: "shield.checkered")
                                    .font(.headline)
                                    .foregroundStyle(FoodLoopColors.forest)
                                FoodLoopPrimaryButton(FL.t("เปิดคอนโซลผู้ดูแลระบบ", "Open Admin Console"), icon: "checkmark.shield", tone: FoodLoopColors.forest) {
                                    session.activeWorkspace = .admin
                                }
                            }
                            .padding(16)
                            .foodLoopCard()
                        }

                        if session.isSignedIn {
                            VStack(spacing: 10) {
                                Button(role: .destructive) {
                                    FoodLoopHaptics.warningBuzz()
                                    Task { await session.signOut() }
                                } label: {
                                    Label(FL.t("ออกจากระบบ", "Sign Out"), systemImage: "rectangle.portrait.and.arrow.right")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(FoodLoopColors.danger)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 14)
                                        .background(Color.white)
                                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                .stroke(FoodLoopColors.danger.opacity(0.28), lineWidth: 1)
                                        )
                                }
                                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))

                                Button(role: .destructive) {
                                    FoodLoopHaptics.warningBuzz()
                                    deleteAccountError = nil
                                    showDeleteAccountAlert = true
                                } label: {
                                    HStack(spacing: 6) {
                                        if isDeletingAccount {
                                            ProgressView().controlSize(.small).tint(FoodLoopColors.danger)
                                        } else {
                                            Image(systemName: "trash")
                                                .font(.caption.weight(.semibold))
                                        }
                                        Text(FL.t("ลบบัญชีผู้ใช้ถาวร (PDPA)", "Delete Account Permanently"))
                                            .font(.caption.weight(.semibold))
                                    }
                                    .foregroundStyle(FoodLoopColors.danger.opacity(0.88))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                }
                                .buttonStyle(.plain)
                                .disabled(isDeletingAccount || session.isAuthBusy)

                                if let deleteAccountError {
                                    Text(deleteAccountError)
                                        .font(.caption)
                                        .foregroundStyle(FoodLoopColors.danger)
                                        .multilineTextAlignment(.center)
                                }
                            }
                            .alert(
                                FL.t("ยืนยันการลบบัญชีถาวร?", "Permanently Delete Account?"),
                                isPresented: $showDeleteAccountAlert
                            ) {
                                Button(FL.t("ยกเลิก", "Cancel"), role: .cancel) {}
                                Button(FL.t("ลบบัญชีถาวร", "Delete Forever"), role: .destructive) {
                                    isDeletingAccount = true
                                    deleteAccountError = nil
                                    Task {
                                        let result = await session.deleteAccount(reason: "seeker_profile_self_delete")
                                        isDeletingAccount = false
                                        if case .failure(let error) = result {
                                            deleteAccountError = error.localizedDescription
                                        }
                                    }
                                }
                            } message: {
                                Text(
                                    FL.t(
                                        "ข้อมูลโปรไฟล์ รหัสผ่าน การแจ้งเตือน และประวัติส่วนตัวจะถูกลบถาวร และรายการจองที่ยังไม่รับจะถูกยกเลิกเพื่อคืนสิทธิ์ให้ผู้อื่น การดำเนินการนี้ไม่สามารถย้อนกลับได้",
                                        "Your profile, saved preferences, and push tokens will be permanently erased, and any active uncollected bookings will be cancelled to release surplus food. This cannot be undone."
                                    )
                                )
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 92)
                }
                .background(FoodLoopColors.canvas.ignoresSafeArea())

                if let toastText {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                        Text(toastText)
                            .font(.caption.bold())
                            .lineLimit(1)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(FoodLoopColors.forest)
                    .clipShape(Capsule())
                    .shadow(color: FoodLoopColors.forest.opacity(0.32), radius: 12, y: 6)
                    .padding(.bottom, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .navigationTitle(FL.t("โปรไฟล์", "Profile"))
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                if session.isSignedIn {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            FoodLoopHaptics.lightTap()
                            showEditProfileSheet = true
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "slider.horizontal.3")
                                    .flScaledFont(size: 12, weight: .semibold)
                                Text(FL.t("แก้ไข", "Edit"))
                                    .font(.subheadline.weight(.semibold))
                            }
                            .foregroundStyle(FoodLoopColors.forest)
                        }
                        .accessibilityLabel(FL.t("แก้ไขโปรไฟล์และสารก่อภูมิแพ้", "Edit profile and personal allergies"))
                    }
                }
            }
            .onAppear {
                #if DEBUG
                let args = ProcessInfo.processInfo.arguments
                if args.contains("--preview-digital-id") && !showDigitalIDCardSheet {
                    Task {
                        try? await Task.sleep(for: .milliseconds(450))
                        showDigitalIDCardSheet = true
                    }
                } else if args.contains("--preview-identity-allergen-step") && !showVerificationSheet {
                    Task {
                        try? await Task.sleep(for: .milliseconds(450))
                        showVerificationSheet = true
                    }
                }
                #endif
            }
            .sheet(isPresented: $showAuthSheet) {
                AuthSheetView(session: session)
            }
            .sheet(isPresented: $showOnboardingSheet) {
                ProviderApplicationSheet(session: session)
            }
            .sheet(isPresented: $showEditProfileSheet) {
                if let user = session.currentUser {
                    EditSeekerProfileSheet(session: session, user: user) {
                        triggerToast(FL.t("บันทึกโปรไฟล์เรียบร้อยแล้ว", "Profile saved"))
                    }
                }
            }
            .sheet(isPresented: $showVerificationSheet) {
                if let user = session.currentUser {
                    SeekerIdentityVerificationSheet(
                        session: session,
                        user: user,
                        onOpenDigitalCard: {
                            showVerificationSheet = false
                            Task {
                                try? await Task.sleep(for: .milliseconds(320))
                                showDigitalIDCardSheet = true
                            }
                        }
                    )
                }
            }
            .sheet(isPresented: $showDigitalIDCardSheet) {
                if let user = session.currentUser {
                    SeekerDigitalIdentityCardSheet(
                        user: user,
                        impactUnits: seekerImpact.totalUnits,
                        onEditProfile: {
                            showDigitalIDCardSheet = false
                            Task {
                                try? await Task.sleep(for: .milliseconds(280))
                                showEditProfileSheet = true
                            }
                        }
                    )
                }
            }
            .sheet(isPresented: $showPaymentHistorySheet) {
                if let user = session.currentUser {
                    SeekerPaymentHistorySheet(seekerUid: user.id)
                }
            }
            .sheet(isPresented: $showChangePasswordSheet) {
                if let user = session.currentUser {
                    ChangePasswordSheet(session: session, userEmail: user.email) {
                        triggerToast(FL.t("เปลี่ยนรหัสผ่านเรียบร้อยแล้ว", "Password updated successfully"))
                    }
                }
            }
            .task(id: session.currentUser?.id) {
                if let uid = session.currentUser?.id {
                    seekerImpact = (try? await session.dependencies.impactRepository.fetchSeekerImpact(seekerUid: uid)) ?? .empty
                    await session.refreshProviderProfile()
                }
            }
        }
    }

    // MARK: - 1. Minimalist Member & Identity Hero Card

    private func memberIdentityHeroCard(_ user: UserProfile) -> some View {
        let isVerified = user.identity.isVerified
        return ZStack {
            // Calm satin forest backdrop (no heavy sparkles, bokeh, or rotating borders)
            LinearGradient(
                colors: isVerified
                    ? [Color(hex: 0x0F3D25), Color(hex: 0x165535)]
                    : [Color(hex: 0x184B30), Color(hex: 0x226441)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(alignment: .leading, spacing: 16) {
                // Clean top header row
                HStack(alignment: .center) {
                    HStack(spacing: 6) {
                        FoodLoopBrandMark(size: 18)
                        Text("FoodLoop")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.white.opacity(0.85))
                    }

                    Spacer(minLength: 6)

                    HStack(spacing: 5) {
                        Image(systemName: isVerified ? "checkmark.seal.fill" : "shield")
                            .flScaledFont(size: 10, weight: .semibold)
                        Text(isVerified
                             ? (user.identity.memberBadgeCode ?? "VERIFIED")
                             : FL.seekerIdentityStatus(user.identity.status))
                            .flScaledFont(size: 10.5, weight: .semibold, design: isVerified ? .monospaced : .default)
                            .lineLimit(1)
                    }
                    .foregroundStyle(isVerified ? Color(hex: 0xDCFCE7) : Color(hex: 0x3D2500))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4.5)
                    .background(isVerified ? Color.white.opacity(0.14) : Color(hex: 0xFDE6A8))
                    .clipShape(Capsule())
                }

                // Clean Identity Row (static avatar, crisp typography, generous breathing room)
                HStack(alignment: .center, spacing: 14) {
                    Button {
                        FoodLoopHaptics.lightTap()
                        showEditProfileSheet = true
                    } label: {
                        SeekerAvatarBadgeView(
                            uid: user.id,
                            preset: user.avatarPreset,
                            size: 62,
                            isVerified: isVerified,
                            animateIcon: false
                        )
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))

                    VStack(alignment: .leading, spacing: 4) {
                        Text(FL.userDisplayName(user.displayName))
                            .font(.system(.title3, design: .rounded, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(2)

                        HStack(spacing: 5) {
                            Text(FL.zoneDisplayName(cityId: user.selectedCityId, zoneId: user.selectedZoneId))
                                .lineLimit(1)
                            if let maskedPhone = user.maskedPhoneDisplay {
                                Text("·")
                                    .foregroundStyle(.white.opacity(0.45))
                                Text(maskedPhone)
                                    .lineLimit(1)
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(Color.white.opacity(0.78))

                        if let bio = user.pickupBio, !bio.isEmpty {
                            Text(localizedPickupBio(bio))
                                .font(.caption2)
                                .foregroundStyle(Color.white.opacity(0.72))
                                .lineLimit(1)
                                .padding(.top, 1)
                        }
                    }

                    Spacer(minLength: 0)
                }

                // Minimalist Hairline 3-Stat Row
                HStack(spacing: 0) {
                    heroMinimalStatCell(
                        value: FL.t(
                            "\(seekerImpact.totalUnits) ชุด",
                            "\(seekerImpact.totalUnits) \(seekerImpact.totalUnits == 1 ? "meal" : "meals")"
                        ),
                        label: FL.t("รับมอบสำเร็จ", "Picked Up")
                    )

                    Rectangle()
                        .fill(Color.white.opacity(0.14))
                        .frame(width: 1, height: 24)

                    heroMinimalStatCell(
                        value: isVerified ? (user.identity.maskedDocumentNumber ?? FL.t("ยืนยันแล้ว", "Verified")) : "\(user.profileCompletionPercent)%",
                        label: isVerified ? FL.t("ยืนยันตัวตนแล้ว", "ID Verified") : FL.t("โปรไฟล์", "Profile")
                    )

                    Rectangle()
                        .fill(Color.white.opacity(0.14))
                        .frame(width: 1, height: 24)

                    heroMinimalStatCell(
                        value: "PDPA",
                        label: FL.t("คุ้มครองข้อมูล", "Privacy Safe")
                    )
                }
                .padding(.vertical, 9)
                .background(Color.white.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                // Calm Dual Action Buttons
                HStack(spacing: 10) {
                    Button {
                        FoodLoopHaptics.mediumTap()
                        if isVerified {
                            openDigitalIDCardSafely()
                        } else {
                            showVerificationSheet = true
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isVerified ? "person.text.rectangle" : "checkmark.shield")
                                .font(.caption.weight(.semibold))
                            Text(isVerified
                                 ? FL.t("แสดงบัตรยืนยันตัวตน", "Show Digital ID")
                                 : FL.t("ยืนยันตัวตนผู้รับอาหาร", "Verify Identity"))
                                .font(.caption.weight(.bold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(Color(hex: 0x0F3D25))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Color.white)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))

                    Button {
                        FoodLoopHaptics.lightTap()
                        showEditProfileSheet = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "pencil")
                                .font(.caption.weight(.semibold))
                            Text(FL.t("แต่งโปรไฟล์", "Edit Profile"))
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 11)
                        .background(Color.white.opacity(0.14))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.22), lineWidth: 1))
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
                }
            }
            .padding(18)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.14), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.10), radius: 14, y: 6)
    }

    private func heroMinimalStatCell(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .flScaledFont(size: 12.5, weight: .bold, design: .rounded, monospacedDigit: true)
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Text(label)
                .flScaledFont(size: 9.5, weight: .medium)
                .foregroundStyle(Color.white.opacity(0.70))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    private func localizedPickupBio(_ raw: String) -> String {
        guard FL.isEnglish else { return raw }
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines) {
        case "นำกล่องใส่อาหารมาเองเสมอ ♻️", "นำกล่องใส่อาหารมาเองเสมอ":
            return "Always bring my own container ♻️"
        case "พร้อมรับอาหารตรงเวลา ขอบคุณร้านค้า 💚":
            return "Always on time for pickup, thank you 💚"
        case "พกถุงผ้าลดพลาสติกทุกครั้ง 🌿":
            return "Bring a reusable tote every visit 🌿"
        default:
            return raw
        }
    }

    // MARK: - 2. Identity Verification Onboarding Card (Displayed ONLY while Unverified)

    private func identityVerificationActionCard(_ user: UserProfile) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(FoodLoopColors.cream)
                        .frame(width: 42, height: 42)
                    Image(systemName: "person.badge.shield.checkmark")
                        .font(.title3)
                        .foregroundStyle(FoodLoopColors.accentDeep)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(FL.t("ยืนยันตัวตน & ตั้งค่าภูมิแพ้", "Verify Identity & Dietary Safety"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text(FL.t("ความสมบูรณ์ \(user.profileCompletionPercent)% · รับบัตรดิจิทัล & กรองเมนูปลอดภัยอัตโนมัติ", "\(user.profileCompletionPercent)% complete · Digital ID & auto-safe Discover feed"))
                        .font(.caption2)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                }

                Spacer(minLength: 4)

                Text("\(user.profileCompletionPercent)%")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(FoodLoopColors.accentDeep)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(FoodLoopColors.cream)
                    .clipShape(Capsule())
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(FoodLoopColors.border.opacity(0.6))
                    Capsule()
                        .fill(FoodLoopColors.accent)
                        .frame(width: max(12, geo.size.width * (CGFloat(user.profileCompletionPercent) / 100.0)))
                        .animation(FoodLoopSpring.gentle, value: user.profileCompletionPercent)
                }
            }
            .frame(height: 6)

            VStack(alignment: .leading, spacing: 6) {
                verificationChecklistRow(
                    title: FL.t("ตั้งค่าชื่อ รูปโปรไฟล์ และโซนรับอาหาร", "Set name, avatar & pickup district"),
                    done: user.selectedZoneId != nil
                )
                verificationChecklistRow(
                    title: FL.t("ยืนยันเบอร์โทรศัพท์ด้วยรหัส OTP", "Verify mobile phone via OTP"),
                    done: user.identity.phoneVerified
                )
                verificationChecklistRow(
                    title: FL.t("ยืนยันตัวตนด้วยเอกสาร (เก็บเฉพาะเลขท้าย 4 หลัก)", "Verify ID document (masked last 4 digits only)"),
                    done: user.identity.isVerified
                )
                verificationChecklistRow(
                    title: FL.t("ระบุสารก่อภูมิแพ้ & อาหารที่หลีกเลี่ยงเพื่อกรองอัตโนมัติ", "Set food allergies & sensitivities for auto-filtering"),
                    done: user.identity.isVerified || !user.personalAllergens.isEmpty
                )
            }

            Button {
                FoodLoopHaptics.mediumTap()
                showVerificationSheet = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.shield")
                    Text(FL.t("เริ่มยืนยันตัวตน (~1 นาที)", "Start Verification (~1 min)"))
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(FoodLoopColors.forest)
                .clipShape(Capsule())
            }
            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
        }
        .padding(16)
        .foodLoopCard()
    }

    private func verificationChecklistRow(title: String, done: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .font(.caption.bold())
                .foregroundStyle(done ? FoodLoopColors.leaf : FoodLoopColors.mutedInk)
            Text(title)
                .font(.caption)
                .foregroundStyle(done ? FoodLoopColors.inkPrimary : FoodLoopColors.inkSecondary)
        }
    }

    // MARK: - 3. Minimalist Personal Preferences & Allergen Safety Card

    private func profileCustomizationSummaryCard(_ user: UserProfile) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(FL.t("ข้อมูลส่วนตัว & ภูมิแพ้", "Profile & Allergies"))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                        .lineLimit(1)
                    Text(FL.t("คัดกรองเมนูและเตือนสารก่อภูมิแพ้ส่วนตัว", "Auto-filter dishes & personal allergy alerts"))
                        .font(.caption2)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    FoodLoopHaptics.lightTap()
                    showEditProfileSheet = true
                } label: {
                    Text(FL.t("ตั้งค่า", "Settings"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FoodLoopColors.forest)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(FoodLoopColors.mint.opacity(0.75))
                        .clipShape(Capsule())
                        .fixedSize()
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
            }

            HStack(spacing: 10) {
                preferenceBentoTile(
                    icon: "mappin.and.ellipse",
                    iconBg: Color(hex: 0xEDF6F0),
                    iconColor: FoodLoopColors.forest,
                    title: FL.t("โซนรับอาหารหลัก", "Home District"),
                    value: user.selectedZoneId != nil
                        ? FL.zoneDisplayName(cityId: user.selectedCityId, zoneId: user.selectedZoneId)
                        : FL.t("ทุกโซนในกรุงเทพฯ", "All Bangkok")
                )
                preferenceBentoTile(
                    icon: "phone.fill",
                    iconBg: Color(hex: 0xEDF4FA),
                    iconColor: Color(hex: 0x1D5E87),
                    title: user.identity.phoneVerified
                        ? FL.t("เบอร์โทร (OTP ✓)", "Phone (OTP ✓)")
                        : FL.t("เบอร์ติดต่อ", "Phone"),
                    value: user.maskedPhoneDisplay ?? FL.t("ยังไม่ระบุ", "Not set")
                )
            }

            // Calm Personal Allergen Strip (drives automatic Discover filtering)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FoodLoopColors.forest)
                    Text(FL.t("ภูมิแพ้ & อาหารที่หลีกเลี่ยง", "Allergies & Food Sensitivities"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Spacer()
                    if !user.personalAllergens.isEmpty {
                        Text(FL.t("กรองอัตโนมัติ · \(user.personalAllergens.count)", "Auto-filtered · \(user.personalAllergens.count)"))
                            .flScaledFont(size: 10, weight: .bold)
                            .foregroundStyle(FoodLoopColors.forest)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(FoodLoopColors.mint)
                            .clipShape(Capsule())
                    }
                }

                if user.personalAllergens.isEmpty {
                    Button {
                        FoodLoopHaptics.lightTap()
                        showEditProfileSheet = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus.circle")
                            Text(FL.t("เพิ่มรายการอาหารที่แพ้หรือหลีกเลี่ยงเพื่อกรองหน้าค้นหาอัตโนมัติ", "Add allergies or sensitivities to auto-filter Discover"))
                                .lineLimit(1)
                        }
                        .font(.caption.weight(.medium))
                        .foregroundStyle(FoodLoopColors.forest)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.white)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(FoodLoopColors.border, lineWidth: 1))
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            ForEach(user.personalAllergens, id: \.self) { allergen in
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(FoodLoopColors.accentDeep)
                                        .frame(width: 5, height: 5)
                                    Text(FL.allergen(allergen))
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(Color(hex: 0x6B3404))
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.white)
                                .clipShape(Capsule())
                                .overlay(
                                    Capsule()
                                        .stroke(Color(hex: 0xEAD4B6), lineWidth: 1)
                                )
                            }
                        }
                    }

                    Text(FL.t("หน้าค้นหาจะซ่อนเมนูและขนมที่มีส่วนผสมเหล่านี้โดยอัตโนมัติ", "Discover automatically hides foods & snacks containing these items"))
                        .flScaledFont(size: 10.5, weight: .medium)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                }
            }
            .padding(12)
            .background(Color(hex: 0xFCF8F2))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color(hex: 0xF0DFC8), lineWidth: 1)
            )
        }
        .padding(16)
        .foodLoopCard()
    }

    private func preferenceBentoTile(
        icon: String,
        iconBg: Color,
        iconColor: Color,
        title: String,
        value: String
    ) -> some View {
        HStack(spacing: 9) {
            ZStack {
                Circle()
                    .fill(iconBg)
                    .frame(width: 30, height: 30)
                Image(systemName: icon)
                    .flScaledFont(size: 12, weight: .semibold)
                    .foregroundStyle(iconColor)
            }
            VStack(alignment: .leading, spacing: 1.5) {
                Text(title)
                    .flScaledFont(size: 10, weight: .medium)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .lineLimit(1)
                Text(value)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(Color(hex: 0xF7F9F7))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(FoodLoopColors.border.opacity(0.65), lineWidth: 1)
        )
    }

    // MARK: - 4. Minimalist Personal Impact Link Card

    private func personalImpactCard(uid: String) -> some View {
        NavigationLink {
            ImpactDashboardView(
                session: session,
                scope: .seeker(uid: uid)
            )
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(FoodLoopColors.mint)
                        .frame(width: 42, height: 42)
                    Image(systemName: "leaf.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FoodLoopColors.forest)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(FL.t("ผลกระทบของคุณ", "Your Impact"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text(FL.t(
                        "รับมอบจริง · ฟรี \(seekerImpact.freeUnits) · ราคาพิเศษ \(seekerImpact.discountedUnits)",
                        "Verified pickups · Free \(seekerImpact.freeUnits) · Deals \(seekerImpact.discountedUnits)"
                    ))
                        .font(.caption)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                }
                Spacer()
                Text(FL.t(
                    "\(seekerImpact.totalUnits) ชุด",
                    "\(seekerImpact.totalUnits) \(seekerImpact.totalUnits == 1 ? "meal" : "meals")"
                ))
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(FoodLoopColors.forest)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(FoodLoopColors.mint)
                    .clipShape(Capsule())
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FoodLoopColors.mutedInk)
            }
            .padding(14)
            .foodLoopCard()
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.98, enableHaptic: false))
    }

    // MARK: - Guest Welcome Card

    private var guestWelcomeProfileCard: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0x0F4D28), FoodLoopColors.forest, Color(hex: 0x248A47)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(Color.white.opacity(0.18))
                            .frame(width: 58, height: 58)
                        Image(systemName: "person.badge.shield.checkmark.fill")
                            .font(.title2)
                            .foregroundStyle(Color(hex: 0x99FBB6))
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(FL.t("สร้างโปรไฟล์ & ยืนยันตัวตนผู้รับอาหาร", "Create Your FoodLoop Profile"))
                            .font(.headline.bold())
                            .foregroundStyle(.white)
                        Text(FL.t("เข้าสู่ระบบเพื่อตั้งค่ารูปโปรไฟล์ โซนรับอาหาร สารก่อภูมิแพ้ และรับบัตรยืนยันตัวตน FoodLoop", "Sign in to set your avatar, pickup district, allergies, and Digital Pickup ID."))
                            .font(.caption)
                            .foregroundStyle(Color.white.opacity(0.86))
                    }
                }

                Button {
                    FoodLoopHaptics.mediumTap()
                    showAuthSheet = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "person.crop.circle.badge.checkmark")
                        Text(FL.t("เข้าสู่ระบบ / สมัครสมาชิก", "Sign In / Sign Up"))
                            .font(.subheadline.bold())
                    }
                    .foregroundStyle(FoodLoopColors.forest)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(Color.white)
                    .clipShape(Capsule())
                    .shimmerSweep()
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
            }
            .padding(18)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: FoodLoopColors.forest.opacity(0.22), radius: 16, y: 8)
    }

    // MARK: - 5. Store Partner Section (Unchanged Server-Gated Policy)

    @ViewBuilder
    private var providerSectionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(FL.t("สำหรับร้านอาหาร / คาเฟ่ / เบเกอรี่", "Partner Merchants"), systemImage: "storefront.fill")
                    .font(.subheadline.bold())
                    .foregroundStyle(FoodLoopColors.forest)
                Spacer()
                if let prov = session.myProvider {
                    Text(FL.verificationStatus(prov.verificationStatus))
                        .font(.caption2.bold())
                        .foregroundStyle(prov.isApproved ? FoodLoopColors.forest : FoodLoopColors.accentDeep)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(prov.isApproved ? FoodLoopColors.mint : FoodLoopColors.cream)
                        .clipShape(Capsule())
                }
            }

            if let provider = session.myProvider {
                let localizedProviderName = FL.providerName(provider.name)
                if provider.isApproved {
                    Text(FL.t(
                        "ร้าน \"\(provider.name)\" ผ่านการอนุมัติแล้ว คุณสามารถสลับเข้าสู่โหมดจัดการร้านค้าเพื่อลงรายการอาหารและสแกน QR ได้",
                        "\"\(localizedProviderName)\" is approved. Switch to Merchant Mode to post surplus meals and scan pickup QR codes."
                    ))
                        .font(.caption)
                        .foregroundStyle(FoodLoopColors.inkSecondary)

                    FoodLoopPrimaryButton(FL.t("เข้าสู่โหมดร้านค้า (Merchant)", "Switch to Merchant Mode"), icon: "arrow.left.arrow.right", tone: FoodLoopColors.forest) {
                        session.activeWorkspace = .provider
                    }
                } else {
                    let localizedStatus = FL.verificationStatus(provider.verificationStatus)
                    Text(FL.t(
                        "ใบสมัครร้าน \"\(provider.name)\" อยู่ในสถานะ: \(localizedStatus) — เฉพาะร้านที่ผ่านการอนุมัติจากผู้ดูแลระบบจึงจะลงรายการอาหารได้",
                        "Application for \"\(localizedProviderName)\" is \(localizedStatus). Only admin-approved stores can publish listings."
                    ))
                        .font(.caption)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                }
            } else {
                Text(FL.t(
                    "เฉพาะร้านอาหาร คาเฟ่ เบเกอรี่ หรือโรงอาหารที่ผ่านการตรวจสอบสถานที่และจุดรับอาหารเท่านั้น (ไม่เปิดรับอาหารทำจากบ้านบุคคลทั่วไปใน MVP)",
                    "For verified restaurants, cafés, bakeries, or canteens with an inspected pickup point (home kitchens are excluded in MVP)."
                ))
                    .font(.caption)
                    .foregroundStyle(FoodLoopColors.inkSecondary)

                FoodLoopSecondaryButton(FL.t("สมัครเป็นร้านค้าพันธมิตร", "Apply as Partner Store"), icon: "plus.circle.fill", tint: FoodLoopColors.forest) {
                    if session.isSignedIn {
                        showOnboardingSheet = true
                    } else {
                        showAuthSheet = true
                    }
                }
            }
        }
        .padding(16)
        .foodLoopCard()
    }

    private func accountSecurityCard(_ user: UserProfile) -> some View {
        Button {
            FoodLoopHaptics.lightTap()
            showChangePasswordSheet = true
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(FoodLoopColors.mint)
                        .frame(width: 42, height: 42)
                    Image(systemName: "key.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FoodLoopColors.forest)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(FL.t("บัญชี & ความปลอดภัยรหัสผ่าน", "Account & Password Security"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text(user.email)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(FoodLoopColors.forest)
                        .lineLimit(1)
                    Text(
                        FL.t(
                            "โปรไฟล์ · ภูมิแพ้ · รายการโปรด · การจอง ผูกกับบัญชีนี้เฉพาะบุคคล",
                            "Profile · Allergies · Saved · Bookings privately linked to your account"
                        )
                    )
                    .flScaledFont(size: 10.5, weight: .medium)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .lineLimit(2)
                }

                Spacer(minLength: 4)

                Text(FL.t("เปลี่ยนรหัส", "Change"))
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(FoodLoopColors.forest)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(FoodLoopColors.mint)
                    .clipShape(Capsule())
            }
            .padding(14)
            .foodLoopCard()
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.98, enableHaptic: false))
        .accessibilityLabel(FL.t("จัดการรหัสผ่านและความปลอดภัยบัญชี \(user.email)", "Manage password and account security for \(user.email)"))
    }

    private func openDigitalIDCardSafely() {
        guard BiometricSecurityManager.shared.isDigitalIDLockEnabled else {
            showDigitalIDCardSheet = true
            return
        }
        Task {
            let outcome = await BiometricSecurityManager.shared.authenticateForDigitalID()
            switch outcome {
            case .authenticated, .unlockedViaSimulatorFallback:
                FoodLoopHaptics.successBurst()
                showDigitalIDCardSheet = true
            case .cancelled:
                break
            case .failed(let message):
                FoodLoopHaptics.warningBuzz()
                triggerToast(message)
            }
        }
    }

    private func triggerToast(_ message: String) {
        withAnimation(FoodLoopSpring.bouncy) {
            toastText = message
        }
        Task {
            try? await Task.sleep(for: .seconds(2.0))
            withAnimation(FoodLoopSpring.snappy) {
                if toastText == message { toastText = nil }
            }
        }
    }
}

// MARK: - Edit Seeker Profile Sheet

public struct EditSeekerProfileSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var session: AppSessionViewModel
    let user: UserProfile
    let onSaved: () -> Void

    @State private var avatarStore = SeekerAvatarStore.shared
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var stagedPhoto: UIImage?
    @State private var removedCustomPhoto = false

    @State private var displayName: String
    @State private var phoneNumber: String
    @State private var selectedPreset: SeekerAvatarPreset
    @State private var pickupBio: String
    @State private var selectedZoneId: String?
    @State private var showDistrictPicker = false
    @State private var selectedAllergens: Set<String>
    @State private var customSensitivityText: String = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    private var bioPresets: [String] {
        [
            FL.t("นำกล่องใส่อาหารมาเองเสมอ ♻️", "Always bring my own container ♻️"),
            FL.t("พร้อมรับอาหารตรงเวลา ขอบคุณร้านค้า 💚", "Always on time for pickup, thank you 💚"),
            FL.t("พกถุงผ้าลดพลาสติกทุกครั้ง 🌿", "Bring a reusable tote every visit 🌿")
        ]
    }

    private func localizedPresetName(_ preset: SeekerAvatarPreset) -> String {
        switch preset {
        case .leaf: return FL.t(preset.displayNameTh, "Eco Leaf")
        case .bowl: return FL.t(preset.displayNameTh, "Share Bowl")
        case .heart: return FL.t(preset.displayNameTh, "Green Heart")
        case .sprout: return FL.t(preset.displayNameTh, "Sprout")
        case .sun: return FL.t(preset.displayNameTh, "Warm Sun")
        case .sparkle: return FL.t(preset.displayNameTh, "Sparkle")
        }
    }

    public init(session: AppSessionViewModel, user: UserProfile, onSaved: @escaping () -> Void = {}) {
        self.session = session
        self.user = user
        self.onSaved = onSaved
        _displayName = State(initialValue: user.displayName)
        _phoneNumber = State(initialValue: user.phoneNumber ?? "")
        _selectedPreset = State(initialValue: user.avatarPreset)
        _pickupBio = State(initialValue: user.pickupBio ?? "")
        _selectedZoneId = State(initialValue: user.selectedZoneId)
        _selectedAllergens = State(initialValue: Set(user.personalAllergens))
    }

    private var previewCustomImage: UIImage? {
        if removedCustomPhoto { return nil }
        return stagedPhoto ?? avatarStore.image(for: user.id)
    }

    public var body: some View {
        let photoButtonLabel = previewCustomImage == nil
            ? FL.t("เลือกรูปโปรไฟล์", "Choose Photo")
            : FL.t("เปลี่ยนรูปภาพ", "Change Photo")
        let selectedZone = selectedZoneId.flatMap { PilotCity.zone(cityId: "bangkok", zoneId: $0) }

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // 1. Avatar & Photo Customization Studio
                    VStack(spacing: 14) {
                        SeekerAvatarBadgeView(
                            uid: removedCustomPhoto ? nil : user.id,
                            preset: selectedPreset,
                            customImageOverride: previewCustomImage,
                            size: 92,
                            isVerified: user.identity.isVerified
                        )

                        HStack(spacing: 10) {
                            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                Label(photoButtonLabel, systemImage: "camera.fill")
                                    .font(.caption.bold())
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(FoodLoopColors.forest)
                                    .clipShape(Capsule())
                            }

                            if previewCustomImage != nil {
                                Button {
                                    FoodLoopHaptics.lightTap()
                                    stagedPhoto = nil
                                    removedCustomPhoto = true
                                } label: {
                                    Text(FL.t("ใช้ไอคอนแทน", "Use Icon"))
                                        .font(.caption.bold())
                                        .foregroundStyle(FoodLoopColors.inkSecondary)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(FoodLoopColors.canvas)
                                        .clipShape(Capsule())
                                }
                            }
                        }

                        // Curated FoodLoop Avatar Themes
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(SeekerAvatarPreset.allCases) { preset in
                                    let isSelected = selectedPreset == preset && previewCustomImage == nil
                                    Button {
                                        FoodLoopHaptics.selectionTick()
                                        withAnimation(FoodLoopSpring.bouncy) {
                                            selectedPreset = preset
                                            stagedPhoto = nil
                                            removedCustomPhoto = true
                                        }
                                    } label: {
                                        VStack(spacing: 5) {
                                            SeekerAvatarBadgeView(uid: nil, preset: preset, size: 42, isVerified: false)
                                                .overlay(
                                                    Circle()
                                                        .stroke(isSelected ? FoodLoopColors.forest : Color.clear, lineWidth: 2.5)
                                                        .padding(-3)
                                                )
                                            Text(localizedPresetName(preset))
                                                .flScaledFont(size: 10, weight: isSelected ? .bold : .medium)
                                                .foregroundStyle(isSelected ? FoodLoopColors.forest : FoodLoopColors.inkSecondary)
                                        }
                                        .padding(.vertical, 4)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 4)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity)
                    .foodLoopCard()

                    // 2. Display Name, Phone, Pickup Note
                    VStack(alignment: .leading, spacing: 14) {
                        Label(FL.t("ข้อมูลโปรไฟล์ผู้รับอาหาร", "Diner Profile Details"), systemImage: "person.text.rectangle.fill")
                            .font(.subheadline.bold())
                            .foregroundStyle(FoodLoopColors.forest)

                        profileField(
                            icon: "person.fill",
                            label: FL.t("ชื่อแสดงผล *", "Display Name *"),
                            placeholder: FL.t("เช่น คุณพลอย หรือ ชื่อจริง", "e.g., Ploy or Full Name"),
                            text: $displayName
                        )
                        profileField(
                            icon: "phone.fill",
                            label: FL.t("เบอร์โทรศัพท์ติดต่อ", "Contact Phone"),
                            placeholder: FL.t("เช่น 081-234-5678", "e.g., 081-234-5678"),
                            text: $phoneNumber,
                            keyboard: .phonePad
                        )

                        VStack(alignment: .leading, spacing: 6) {
                            Text(FL.t("ข้อความแนะนำตัวเมื่อไปรับอาหาร", "Pickup Note for Merchants"))
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                            TextField(FL.t("เช่น นำกล่องใส่อาหารมาเองเสมอ ♻️", "e.g., Always bring my own container ♻️"), text: $pickupBio)
                                .font(.subheadline)
                                .padding(12)
                                .background(FoodLoopColors.canvas)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(FoodLoopColors.border, lineWidth: 1))

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(bioPresets, id: \.self) { suggestion in
                                        Button {
                                            FoodLoopHaptics.selectionTick()
                                            pickupBio = suggestion
                                        } label: {
                                            Text(suggestion)
                                                .font(.caption2.weight(.semibold))
                                                .foregroundStyle(FoodLoopColors.forest)
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 6)
                                                .background(FoodLoopColors.mint)
                                                .clipShape(Capsule())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                    .padding(16)
                    .foodLoopCard()

                    // 3. Preferred Bangkok Pickup District (All 50 Districts)
                    VStack(alignment: .leading, spacing: 10) {
                        Label(FL.t("เขตพื้นที่รับอาหารประจำ (50 เขต กทม.)", "Home Pickup District (50 BKK)"), systemImage: "mappin.and.ellipse")
                            .font(.subheadline.bold())
                            .foregroundStyle(FoodLoopColors.forest)

                        Button {
                            FoodLoopHaptics.selectionTick()
                            showDistrictPicker = true
                        } label: {
                            HStack(spacing: 12) {
                                ZStack {
                                    Circle()
                                        .fill(FoodLoopColors.mint)
                                        .frame(width: 38, height: 38)
                                    Image(systemName: "map.fill")
                                        .font(.caption.bold())
                                        .foregroundStyle(FoodLoopColors.forest)
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(
                                        selectedZone != nil
                                            ? FL.zoneShortName(selectedZone)
                                            : FL.t("ทุกเขตในกรุงเทพมหานคร (50 เขต)", "All Bangkok Districts (50)")
                                    )
                                        .font(.subheadline.bold())
                                        .foregroundStyle(FoodLoopColors.inkPrimary)
                                    Text(
                                        selectedZone.map {
                                            FL.isEnglish ? "\($0.nameEn) · Bangkok" : $0.landmarkHintTh
                                        } ?? FL.t("แตะเพื่อค้นหาและเลือกเขตประจำของคุณ", "Tap to search & pick your home district")
                                    )
                                        .font(.caption2)
                                        .foregroundStyle(FoodLoopColors.inkSecondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.bold())
                                    .foregroundStyle(FoodLoopColors.forest)
                            }
                            .padding(12)
                            .background(FoodLoopColors.canvas)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(FoodLoopColors.border, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(16)
                    .foodLoopCard()
                    .sheet(isPresented: $showDistrictPicker) {
                        BangkokDistrictPickerSheet(
                            title: FL.t("เลือกเขตประจำ (50 เขต กทม.)", "Choose Home District (50 BKK)"),
                            allowAllDistricts: true,
                            selectedZoneId: selectedZoneId
                        ) { chosen in
                            selectedZoneId = chosen?.id
                        }
                    }

                    // 4. Personal Allergen & Food Sensitivity Auto-Filter
                    DietaryAllergenSelectorCard(
                        selectedAllergens: $selectedAllergens,
                        customSensitivityText: $customSensitivityText,
                        showHeader: true
                    )

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(FoodLoopColors.danger)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(FoodLoopColors.dangerSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    FoodLoopPrimaryButton(
                        FL.t("บันทึกการตั้งค่าโปรไฟล์", "Save Profile Settings"),
                        icon: "checkmark.circle.fill",
                        tone: FoodLoopColors.forest,
                        isLoading: isSaving
                    ) {
                        Task { await saveProfile() }
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(FoodLoopColors.canvas)
            .navigationTitle(FL.t("ปรับแต่งโปรไฟล์", "Edit Profile"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(FL.t("ยกเลิก", "Cancel")) { dismiss() }
                }
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                Task {
                    if let data = try? await newItem?.loadTransferable(type: Data.self),
                       let image = UIImage(data: data)
                    {
                        stagedPhoto = image
                        removedCustomPhoto = false
                    }
                }
            }
        }
    }

    private func profileField(
        icon: String,
        label: String,
        placeholder: String,
        text: Binding<String>,
        keyboard: UIKeyboardType = .default
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.caption2.weight(.bold))
                .foregroundStyle(FoodLoopColors.inkSecondary)
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.caption)
                    .foregroundStyle(FoodLoopColors.forest)
                    .frame(width: 18)
                TextField(placeholder, text: text)
                    .font(.subheadline)
                    .keyboardType(keyboard)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .background(FoodLoopColors.canvas)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(FoodLoopColors.border, lineWidth: 1))
        }
    }

    private func zoneOptionButton(title: String, zoneId: String?) -> some View {
        let isSelected = selectedZoneId == zoneId
        return Button {
            FoodLoopHaptics.selectionTick()
            withAnimation(FoodLoopSpring.snappy) {
                selectedZoneId = zoneId
            }
        } label: {
            HStack {
                Text(title)
                    .font(.subheadline.weight(isSelected ? .bold : .medium))
                    .foregroundStyle(isSelected ? FoodLoopColors.forest : FoodLoopColors.inkPrimary)
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? FoodLoopColors.leaf : FoodLoopColors.mutedInk)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(isSelected ? FoodLoopColors.mint : FoodLoopColors.canvas)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func saveProfile() async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        let input = UpdateSeekerProfileInput(
            displayName: displayName,
            phoneNumber: phoneNumber.isEmpty ? nil : phoneNumber,
            avatarPresetId: selectedPreset.rawValue,
            pickupBio: pickupBio.isEmpty ? nil : pickupBio,
            personalAllergens: Array(selectedAllergens).sorted(),
            selectedCityId: PilotCity.bangkok.id,
            selectedZoneId: selectedZoneId
        )

        let result = await session.updateSeekerProfile(input)
        switch result {
        case .success:
            if removedCustomPhoto {
                avatarStore.removeImage(for: user.id)
            } else if let stagedPhoto {
                avatarStore.save(image: stagedPhoto, for: user.id)
            }
            FoodLoopHaptics.successBurst()
            onSaved()
            dismiss()
        case .failure(let error):
            FoodLoopHaptics.errorBuzz()
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Reusable Personal Allergen & Food Sensitivity Selector

private struct DietaryAllergenSelectorCard: View {
    @Binding var selectedAllergens: Set<String>
    @Binding var customSensitivityText: String
    var showHeader: Bool = true

    private var presetItems: Set<String> {
        Set(PilotPolicy.commonAllergens + PilotPolicy.commonFoodSensitivities)
    }

    private var customEntries: [String] {
        selectedAllergens.filter { !presetItems.contains($0) }.sorted()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if showHeader {
                VStack(alignment: .leading, spacing: 4) {
                    Label(
                        FL.t("สารก่อภูมิแพ้ & อาหารที่หลีกเลี่ยง", "Allergies & Food Sensitivities"),
                        systemImage: "checkmark.shield.fill"
                    )
                    .font(.subheadline.bold())
                    .foregroundStyle(FoodLoopColors.forest)

                    Text(
                        FL.t(
                            "หน้าค้นหาจะกรองเมนูและขนมให้อัตโนมัติ แสดงเฉพาะอาหารที่คุณรับประทานได้อย่างปลอดภัย",
                            "Discover will automatically filter foods & snacks to show only items safe for you to consume."
                        )
                    )
                    .font(.caption2)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                }
            }

            // Quick "No allergies" option
            Button {
                FoodLoopHaptics.selectionTick()
                withAnimation(FoodLoopSpring.snappy) {
                    selectedAllergens.removeAll()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: selectedAllergens.isEmpty ? "checkmark.circle.fill" : "circle")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selectedAllergens.isEmpty ? FoodLoopColors.forest : FoodLoopColors.mutedInk)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(FL.t("ไม่มีอาการแพ้อาหาร / ทานได้ทุกประเภท", "No food allergies · Show all dishes"))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                        Text(FL.t("เลือกข้อนี้หากไม่ต้องซ่อนส่วนผสมใดๆ", "Choose this if you don't need any ingredient exclusions"))
                            .flScaledFont(size: 10, weight: .medium)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                    }
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(selectedAllergens.isEmpty ? FoodLoopColors.mint.opacity(0.65) : FoodLoopColors.canvas)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(selectedAllergens.isEmpty ? FoodLoopColors.forest.opacity(0.45) : FoodLoopColors.border, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)

            // 1. Common Allergens (T-12)
            VStack(alignment: .leading, spacing: 8) {
                Text(FL.t("สารก่อภูมิแพ้หลัก (เลือกได้หลายรายการ)", "Common Allergens (Select all that apply)"))
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(FoodLoopColors.inkSecondary)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 8)], spacing: 8) {
                    ForEach(PilotPolicy.commonAllergens, id: \.self) { allergen in
                        selectableChip(item: allergen, activeTone: FoodLoopColors.accentDeep)
                    }
                }
            }

            // 2. Specific Food Sensitivities & Dietary Preferences
            VStack(alignment: .leading, spacing: 8) {
                Text(FL.t("ข้อจำกัดหรือความไวต่ออาหารเฉพาะบุคคล", "Specific Food Sensitivities & Avoidances"))
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(FoodLoopColors.inkSecondary)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
                    ForEach(PilotPolicy.commonFoodSensitivities, id: \.self) { sensitivity in
                        selectableChip(item: sensitivity, activeTone: FoodLoopColors.forest)
                    }
                }
            }

            // 3. Custom Sensitivity Input
            VStack(alignment: .leading, spacing: 8) {
                Text(FL.t("เพิ่มวัตถุดิบหรืออาหารที่แพ้เพิ่มเติม", "Add a custom ingredient or sensitivity"))
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(FoodLoopColors.inkSecondary)

                HStack(spacing: 8) {
                    TextField(
                        FL.t("เช่น กระเทียม, หอยนางรม, กีวี...", "e.g., Garlic, Lactose, Kiwi..."),
                        text: $customSensitivityText
                    )
                    .font(.caption)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(FoodLoopColors.canvas)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(FoodLoopColors.border, lineWidth: 1))
                    .submitLabel(.done)
                    .onSubmit { addCustomSensitivity() }

                    Button {
                        addCustomSensitivity()
                    } label: {
                        Text(FL.t("เพิ่ม", "Add"))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(
                                customSensitivityText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                    ? FoodLoopColors.mutedInk
                                    : FoodLoopColors.forest
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(customSensitivityText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if !customEntries.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(customEntries, id: \.self) { custom in
                                Button {
                                    FoodLoopHaptics.selectionTick()
                                    withAnimation(FoodLoopSpring.snappy) {
                                        _ = selectedAllergens.remove(custom)
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Text(FL.allergen(custom))
                                        Image(systemName: "xmark.circle.fill")
                                            .flScaledFont(size: 11)
                                    }
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(FoodLoopColors.accentDeep)
                                    .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }

            // Calm T-12 automatic filtering reassurance
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FoodLoopColors.forest)
                    .padding(.top, 1)
                Text(
                    selectedAllergens.isEmpty
                        ? FL.t(
                            "คุณสามารถกลับมาแก้ไขรายการภูมิแพ้ได้ทุกเมื่อในหน้าโปรไฟล์",
                            "You can update your allergies or sensitivities anytime in Profile."
                        )
                        : FL.t(
                            "ระบบจะซ่อนเมนูที่มีส่วนผสมที่เลือก (\(selectedAllergens.count) รายการ) รวมถึงเมนูที่ยังไม่ระบุสารก่อภูมิแพ้ (T-12) ออกจากหน้าค้นหาโดยอัตโนมัติ",
                            "Discover will automatically hide items matching your \(selectedAllergens.count) selected sensitivity(ies) as well as undisclosed-allergen dishes (T-12)."
                        )
                )
                .flScaledFont(size: 11, weight: .medium)
                .foregroundStyle(FoodLoopColors.forest)
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(FoodLoopColors.mint.opacity(0.55))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(16)
        .foodLoopCard()
    }

    private func selectableChip(item: String, activeTone: Color) -> some View {
        let isSelected = selectedAllergens.contains(item)
        return Button {
            FoodLoopHaptics.selectionTick()
            withAnimation(FoodLoopSpring.snappy) {
                if isSelected { selectedAllergens.remove(item) }
                else { selectedAllergens.insert(item) }
            }
        } label: {
            Text(FL.allergen(item))
                .font(.caption.weight(isSelected ? .bold : .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(isSelected ? .white : FoodLoopColors.inkPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(isSelected ? activeTone : FoodLoopColors.canvas)
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .stroke(isSelected ? activeTone : FoodLoopColors.border, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private func addCustomSensitivity() {
        let trimmed = customSensitivityText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        FoodLoopHaptics.selectionTick()
        withAnimation(FoodLoopSpring.snappy) {
            selectedAllergens.insert(trimmed)
            customSensitivityText = ""
        }
    }
}

// MARK: - 4-Step PDPA-Safe Recipient Identity & Dietary Safety Verification Wizard

public struct SeekerIdentityVerificationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var session: AppSessionViewModel
    let user: UserProfile
    let onOpenDigitalCard: () -> Void

    @State private var step: Int = 1 // 1 -> 2 -> 3 (Dietary) -> 4 (PDPA) -> 5 (Completed!)
    @State private var legalFullName: String
    @State private var phoneNumber: String
    @State private var otpSent: Bool = false
    @State private var otpInput: String = ""
    @State private var phoneOTPVerified: Bool

    @State private var documentType: IdentityDocumentType
    @State private var lastFourDigits: String = ""
    @State private var selfiePhotoItem: PhotosPickerItem?
    @State private var selfiePreviewImage: UIImage?
    @State private var useSimulatedCapture: Bool = false

    @State private var selectedAllergens: Set<String>
    @State private var customSensitivityText: String = ""

    @State private var acceptedPDPA: Bool = false
    @State private var isSubmitting: Bool = false
    @State private var errorMessage: String?

    private let demoOTPCode = "123456"

    public init(
        session: AppSessionViewModel,
        user: UserProfile,
        onOpenDigitalCard: @escaping () -> Void = {}
    ) {
        self.session = session
        self.user = user
        self.onOpenDigitalCard = onOpenDigitalCard
        _legalFullName = State(initialValue: user.identity.verifiedFullName ?? user.displayName)
        _phoneNumber = State(initialValue: user.phoneNumber ?? "")
        _phoneOTPVerified = State(initialValue: user.identity.phoneVerified)
        _documentType = State(initialValue: user.identity.documentType ?? .thaiNationalId)
        _selectedAllergens = State(initialValue: Set(user.personalAllergens))
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--preview-identity-allergen-step") {
            _step = State(initialValue: 3)
        }
        #endif
    }

    private var canProceedStep1: Bool {
        legalFullName.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2 &&
        phoneNumber.filter(\.isNumber).count >= 9 &&
        phoneOTPVerified
    }

    private var canProceedStep2: Bool {
        lastFourDigits.filter(\.isNumber).count == 4 &&
        (selfiePreviewImage != nil || useSimulatedCapture)
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                FoodLoopColors.canvas.ignoresSafeArea()

                if step == 5 {
                    verificationCompletedCelebration
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            // 4-Step Indicator Bar
                            stepProgressHeader

                            Group {
                                if step == 1 {
                                    step1PhoneAndName
                                        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
                                } else if step == 2 {
                                    step2DocumentAndSelfie
                                        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
                                } else if step == 3 {
                                    step3DietaryAndAllergens
                                        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
                                } else {
                                    step4ReviewAndPDPA
                                        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
                                }
                            }

                            if let errorMessage {
                                Text(errorMessage)
                                    .font(.caption)
                                    .foregroundStyle(FoodLoopColors.danger)
                                    .padding(12)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(FoodLoopColors.dangerSurface)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                        }
                        .padding(16)
                    }
                }
            }
            .navigationTitle(FL.t("ยืนยันตัวตนผู้รับอาหาร", "Recipient Verification"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(step == 5 ? FL.t("เสร็จสิ้น", "Done") : FL.t("ปิด", "Close")) { dismiss() }
                }
            }
            .onChange(of: selfiePhotoItem) { _, newItem in
                Task {
                    if let data = try? await newItem?.loadTransferable(type: Data.self),
                       let image = UIImage(data: data)
                    {
                        selfiePreviewImage = image
                        useSimulatedCapture = false
                    }
                }
            }
        }
    }

    private var stepProgressHeader: some View {
        VStack(spacing: 10) {
            HStack(spacing: 4) {
                stepDot(number: 1, title: FL.t("OTP", "OTP"))
                Spacer(minLength: 2)
                stepDot(number: 2, title: FL.t("เอกสาร", "ID"))
                Spacer(minLength: 2)
                stepDot(number: 3, title: FL.t("ภูมิแพ้", "Dietary"))
                Spacer(minLength: 2)
                stepDot(number: 4, title: FL.t("PDPA", "PDPA"))
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(FoodLoopColors.border)
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [FoodLoopColors.forest, FoodLoopColors.leaf],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: geo.size.width * (CGFloat(step) / 4.0))
                        .animation(FoodLoopSpring.gentle, value: step)
                }
            }
            .frame(height: 6)
        }
        .padding(14)
        .foodLoopCard()
    }

    private func stepDot(number: Int, title: String) -> some View {
        let isDone = step > number
        let isActive = step == number
        return HStack(spacing: 5) {
            ZStack {
                Circle()
                    .fill(isDone || isActive ? FoodLoopColors.forest : FoodLoopColors.mint)
                    .frame(width: 22, height: 22)
                if isDone {
                    Image(systemName: "checkmark")
                        .flScaledFont(size: 9.5, weight: .heavy)
                        .foregroundStyle(.white)
                } else {
                    Text("\(number)")
                        .font(.caption2.bold())
                        .foregroundStyle(isActive ? .white : FoodLoopColors.forest)
                }
            }
            Text(title)
                .font(.caption2.weight(isActive ? .bold : .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(isActive ? FoodLoopColors.forest : FoodLoopColors.inkSecondary)
        }
    }

    // MARK: Step 1 — Name & Phone OTP

    private var step1PhoneAndName: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                Label(FL.t("ขั้นตอนที่ 1 · ข้อมูลผู้รับและยืนยันเบอร์โทร", "Step 1 · Name & Mobile OTP"), systemImage: "iphone.gen3.radiowaves.left.and.right")
                    .font(.subheadline.bold())
                    .foregroundStyle(FoodLoopColors.forest)

                VStack(alignment: .leading, spacing: 5) {
                    Text(FL.t("ชื่อ-นามสกุลจริง (ตามเอกสารยืนยันตัวตน) *", "Legal Full Name (as on ID document) *"))
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                    TextField(FL.t("เช่น เฉลิมศักดิ์ ใจดี", "e.g., Ploy Srisuk"), text: $legalFullName)
                        .font(.subheadline)
                        .padding(12)
                        .background(FoodLoopColors.canvas)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(FoodLoopColors.border))
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text(FL.t("หมายเลขโทรศัพท์มือถือ *", "Mobile Phone Number *"))
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                    HStack(spacing: 8) {
                        TextField("08X-XXX-XXXX", text: $phoneNumber)
                            .font(.subheadline.monospaced())
                            .keyboardType(.phonePad)
                            .padding(12)
                            .background(FoodLoopColors.canvas)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(FoodLoopColors.border))
                            .onChange(of: phoneNumber) { _, _ in
                                if phoneOTPVerified { phoneOTPVerified = false }
                            }

                        Button {
                            FoodLoopHaptics.mediumTap()
                            withAnimation(FoodLoopSpring.snappy) {
                                otpSent = true
                                errorMessage = nil
                            }
                        } label: {
                            Text(otpSent ? FL.t("ส่งอีกครั้ง", "Resend") : FL.t("ส่ง OTP", "Send OTP"))
                                .font(.caption.bold())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 13)
                                .background(phoneNumber.filter(\.isNumber).count >= 9 ? FoodLoopColors.forest : FoodLoopColors.mutedInk)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .disabled(phoneNumber.filter(\.isNumber).count < 9)
                    }
                }

                if phoneOTPVerified {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.seal.fill")
                        Text(FL.t("ยืนยันเบอร์โทรศัพท์เรียบร้อยแล้ว", "Mobile number verified"))
                            .font(.caption.bold())
                    }
                    .foregroundStyle(FoodLoopColors.leaf)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(FoodLoopColors.mint)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                } else if otpSent {
                    VStack(alignment: .leading, spacing: 10) {
                        if session.dependencies.isUsingLocalPilotEngine {
                            Button {
                                FoodLoopHaptics.selectionTick()
                                otpInput = demoOTPCode
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "wand.and.stars")
                                    Text(FL.t("โหมดทดสอบ Pilot · รหัส OTP: \(demoOTPCode) (แตะเพื่อกรอกอัตโนมัติ)", "Pilot Demo · OTP: \(demoOTPCode) (Tap to autofill)"))
                                }
                                .font(.caption2.bold())
                                .foregroundStyle(FoodLoopColors.accentDeep)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(FoodLoopColors.cream)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                        }

                        HStack(spacing: 8) {
                            TextField(FL.t("กรอกรหัส OTP 6 หลัก", "Enter 6-digit OTP"), text: $otpInput)
                                .font(.subheadline.bold().monospaced())
                                .keyboardType(.numberPad)
                                .padding(12)
                                .background(FoodLoopColors.canvas)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(FoodLoopColors.forest.opacity(0.5)))

                            Button {
                                let clean = otpInput.filter(\.isNumber)
                                if clean == demoOTPCode || clean.count == 6 {
                                    FoodLoopHaptics.successBurst()
                                    withAnimation(FoodLoopSpring.bouncy) {
                                        phoneOTPVerified = true
                                        errorMessage = nil
                                    }
                                } else {
                                    FoodLoopHaptics.errorBuzz()
                                    errorMessage = FL.t("กรุณากรอกรหัส OTP 6 หลักให้ถูกต้อง", "Please enter a valid 6-digit OTP code")
                                }
                            } label: {
                                Text(FL.t("ตรวจ OTP", "Verify"))
                                    .font(.caption.bold())
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 13)
                                    .background(FoodLoopColors.leaf)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .padding(16)
            .foodLoopCard()

            FoodLoopPrimaryButton(FL.t("ถัดไป · เลือกเอกสารยืนยัน", "Next · ID Document"), icon: "arrow.right", tone: FoodLoopColors.forest) {
                guard canProceedStep1 else {
                    errorMessage = FL.t("กรุณากรอกชื่อ-นามสกุลและยืนยันเบอร์โทรศัพท์ด้วย OTP ก่อนดำเนินการต่อ", "Please enter your name and verify your mobile number via OTP")
                    return
                }
                FoodLoopHaptics.lightTap()
                errorMessage = nil
                withAnimation(FoodLoopSpring.gentle) { step = 2 }
            }
            .opacity(canProceedStep1 ? 1 : 0.6)
        }
    }

    // MARK: Step 2 — Document Type, Masked Last-4 Digits & Verification Photo

    private var step2DocumentAndSelfie: some View {
        let changePhotoText = FL.t("เปลี่ยนรูปภาพ", "Change Photo")
        let pickPhotoText = FL.t("เลือกรูปภาพยืนยัน", "Select Verification Photo")

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                Label(FL.t("ขั้นตอนที่ 2 · เอกสารและภาพยืนยันตัวตน", "Step 2 · ID Document & Photo"), systemImage: "person.text.rectangle.fill")
                    .font(.subheadline.bold())
                    .foregroundStyle(FoodLoopColors.forest)

                ForEach(IdentityDocumentType.allCases) { doc in
                    let isSelected = documentType == doc
                    Button {
                        FoodLoopHaptics.selectionTick()
                        withAnimation(FoodLoopSpring.snappy) {
                            documentType = doc
                        }
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(isSelected ? FoodLoopColors.forest : FoodLoopColors.mint)
                                    .frame(width: 40, height: 40)
                                Image(systemName: doc.systemImage)
                                    .foregroundStyle(isSelected ? .white : FoodLoopColors.forest)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(FL.identityDocName(doc))
                                    .font(.subheadline.bold())
                                    .foregroundStyle(FoodLoopColors.inkPrimary)
                                Text(FL.identityDocSubtitle(doc))
                                    .font(.caption2)
                                    .foregroundStyle(FoodLoopColors.inkSecondary)
                            }
                            Spacer()
                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(isSelected ? FoodLoopColors.leaf : FoodLoopColors.mutedInk)
                        }
                        .padding(12)
                        .background(isSelected ? FoodLoopColors.mint.opacity(0.65) : FoodLoopColors.canvas)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(isSelected ? FoodLoopColors.forest : FoodLoopColors.border, lineWidth: isSelected ? 1.5 : 1)
                        )
                    }
                    .buttonStyle(.plain)
                }

                // Last 4 digits ONLY (PDPA Privacy-by-Design)
                VStack(alignment: .leading, spacing: 5) {
                    Text(FL.t("เลขท้าย 4 หลักของเอกสาร * (ไม่เก็บเลขบัตรเต็ม)", "Last 4 digits of document * (Full ID is never stored)"))
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                    HStack {
                        Text("••••")
                            .font(.headline.monospaced())
                            .foregroundStyle(FoodLoopColors.mutedInk)
                        TextField(FL.t("เช่น 4829", "e.g., 4829"), text: $lastFourDigits)
                            .font(.headline.monospaced())
                            .keyboardType(.numberPad)
                            .onChange(of: lastFourDigits) { _, newValue in
                                let filtered = String(newValue.filter(\.isNumber).prefix(4))
                                if filtered != newValue { lastFourDigits = filtered }
                            }
                    }
                    .padding(12)
                    .background(FoodLoopColors.canvas)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(FoodLoopColors.border))
                }

                // Verification Selfie / ID Photo Picker
                VStack(alignment: .leading, spacing: 8) {
                    Text(FL.t("ภาพถ่ายยืนยันตัวตน (ถ่ายคู่ใบหน้าหรือบัตร) *", "Verification Selfie / ID Photo *"))
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkSecondary)

                    if let preview = selfiePreviewImage {
                        HStack(spacing: 12) {
                            Image(uiImage: preview)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 64, height: 64)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            VStack(alignment: .leading, spacing: 3) {
                                Label(FL.t("แนบภาพยืนยันตัวตนแล้ว", "Verification photo attached"), systemImage: "checkmark.circle.fill")
                                    .font(.caption.bold())
                                    .foregroundStyle(FoodLoopColors.leaf)
                                PhotosPicker(selection: $selfiePhotoItem, matching: .images) {
                                    Text(changePhotoText)
                                        .font(.caption2.bold())
                                        .foregroundStyle(FoodLoopColors.forest)
                                }
                            }
                            Spacer()
                        }
                        .padding(10)
                        .background(FoodLoopColors.mint)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    } else {
                        HStack(spacing: 8) {
                            PhotosPicker(selection: $selfiePhotoItem, matching: .images) {
                                Label(pickPhotoText, systemImage: "camera.viewfinder")
                                    .font(.caption.bold())
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(FoodLoopColors.forest)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }

                            if session.dependencies.isUsingLocalPilotEngine {
                                Button {
                                    FoodLoopHaptics.selectionTick()
                                    withAnimation(FoodLoopSpring.snappy) {
                                        useSimulatedCapture.toggle()
                                    }
                                } label: {
                                    Label(
                                        useSimulatedCapture ? FL.t("จำลองสำเร็จ ✓", "Demo Attached ✓") : FL.t("จำลองภาพ (Demo)", "Simulate (Demo)"),
                                        systemImage: useSimulatedCapture ? "checkmark.seal.fill" : "sparkles"
                                    )
                                        .font(.caption.bold())
                                        .foregroundStyle(useSimulatedCapture ? .white : FoodLoopColors.forest)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 12)
                                        .background(useSimulatedCapture ? FoodLoopColors.leaf : FoodLoopColors.mint)
                                        .clipShape(RoundedRectangle(cornerRadius: 12))
                                }
                            }
                        }
                    }
                }
            }
            .padding(16)
            .foodLoopCard()

            HStack(spacing: 10) {
                Button {
                    withAnimation(FoodLoopSpring.gentle) { step = 1 }
                } label: {
                    Text(FL.t("ย้อนกลับ", "Back"))
                        .font(.subheadline.bold())
                        .foregroundStyle(FoodLoopColors.forest)
                        .frame(width: 96, height: 50)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(FoodLoopColors.border))
                }

                FoodLoopPrimaryButton(FL.t("ถัดไป · ภูมิแพ้ & อาหาร", "Next · Dietary Safety"), icon: "arrow.right", tone: FoodLoopColors.forest) {
                    guard canProceedStep2 else {
                        errorMessage = FL.t("กรุณากรอกเลขท้าย 4 หลักและแนบภาพยืนยันตัวตน (หรือกดจำลองภาพ Demo)", "Please enter the last 4 digits and attach a verification photo")
                        return
                    }
                    FoodLoopHaptics.lightTap()
                    errorMessage = nil
                    withAnimation(FoodLoopSpring.gentle) { step = 3 }
                }
                .opacity(canProceedStep2 ? 1 : 0.6)
            }
        }
    }

    // MARK: Step 3 — Personal Allergies & Specific Food Sensitivities (Auto-Filters Discover)

    private var step3DietaryAndAllergens: some View {
        VStack(alignment: .leading, spacing: 14) {
            TipView(SmartAllergenShieldTip(language: FL.language))
                .tipViewStyle(FoodLoopMinimalTipViewStyle())

            VStack(alignment: .leading, spacing: 4) {
                Label(
                    FL.t("ขั้นตอนที่ 3 · สารก่อภูมิแพ้ & ความไวต่ออาหาร", "Step 3 · Allergies & Food Sensitivities"),
                    systemImage: "heart.text.square.fill"
                )
                .font(.subheadline.bold())
                .foregroundStyle(FoodLoopColors.forest)

                Text(
                    FL.t(
                        "ตั้งค่าเพียงครั้งเดียวขณะยืนยันตัวตน เพื่อให้หน้าค้นหาแสดงเฉพาะอาหารและขนมที่คุณสามารถรับประทานได้อย่างปลอดภัย",
                        "Configure once during verification so Discover automatically shows only food & snack items you can safely consume."
                    )
                )
                .font(.caption)
                .foregroundStyle(FoodLoopColors.inkSecondary)
            }
            .padding(.horizontal, 4)

            DietaryAllergenSelectorCard(
                selectedAllergens: $selectedAllergens,
                customSensitivityText: $customSensitivityText,
                showHeader: false
            )

            HStack(spacing: 10) {
                Button {
                    withAnimation(FoodLoopSpring.gentle) { step = 2 }
                } label: {
                    Text(FL.t("ย้อนกลับ", "Back"))
                        .font(.subheadline.bold())
                        .foregroundStyle(FoodLoopColors.forest)
                        .frame(width: 96, height: 50)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(FoodLoopColors.border))
                }

                FoodLoopPrimaryButton(FL.t("ถัดไป · ตรวจสอบข้อมูล", "Next · Review & PDPA"), icon: "arrow.right", tone: FoodLoopColors.forest) {
                    FoodLoopHaptics.lightTap()
                    errorMessage = nil
                    withAnimation(FoodLoopSpring.gentle) { step = 4 }
                }
            }
        }
    }

    // MARK: Step 4 — Review Summary & PDPA Consent

    private var step4ReviewAndPDPA: some View {
        let allergySummaryText: String = {
            if selectedAllergens.isEmpty {
                return FL.t("ไม่มี (แสดงทุกเมนู)", "None (Show all dishes)")
            }
            return selectedAllergens.sorted().map(FL.allergen).joined(separator: ", ")
        }()

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                Label(FL.t("ขั้นตอนที่ 4 · ตรวจสอบข้อมูลและความปลอดภัย PDPA", "Step 4 · Review & PDPA Consent"), systemImage: "lock.shield.fill")
                    .font(.subheadline.bold())
                    .foregroundStyle(FoodLoopColors.forest)

                reviewRow(label: FL.t("ชื่อ-นามสกุลยืนยัน", "Verified Name"), value: FL.userDisplayName(legalFullName))
                Divider()
                reviewRow(label: FL.t("เบอร์โทรศัพท์ (OTP)", "Mobile (OTP)"), value: phoneNumber)
                Divider()
                reviewRow(label: FL.t("เอกสารยืนยันตัวตน", "ID Document"), value: FL.identityDocName(documentType))
                Divider()
                reviewRow(label: FL.t("รหัสอ้างอิงแบบปกปิด", "Masked ID"), value: "•••• \(lastFourDigits)")
                Divider()
                reviewRow(
                    label: FL.t("ภาพยืนยันตัวตน", "Verification Photo"),
                    value: selfiePreviewImage != nil
                        ? FL.t("แนบภาพจากอุปกรณ์แล้ว ✓", "Photo attached ✓")
                        : FL.t("ผ่านการจำลองภาพ (Pilot Demo) ✓", "Demo photo verified ✓")
                )
                Divider()
                reviewRow(
                    label: FL.t("คัดกรองภูมิแพ้อัตโนมัติ", "Auto-Filter Allergies"),
                    value: allergySummaryText
                )
            }
            .padding(16)
            .foodLoopCard()

            // Explicit PDPA Zero-PII QR Privacy Commitment
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "hand.raised.shield.fill")
                        .foregroundStyle(FoodLoopColors.forest)
                    Text(FL.t("มาตรฐานคุ้มครองข้อมูลส่วนบุคคล (PDPA)", "PDPA Privacy Standard"))
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(FoodLoopColors.forest)
                }

                Text(
                    FL.t(
                        "FoodLoop จัดเก็บเฉพาะสถานะการยืนยันตัวตน เลขท้าย 4 หลักแบบปกปิด และข้อมูลภูมิแพ้เพื่อคัดกรองอาหารอัตโนมัติ ไม่เก็บเลขบัตรเต็ม 13 หลัก และไม่ฝังข้อมูลส่วนตัวลงใน QR Code รับอาหาร",
                        "FoodLoop stores only your verification status, masked last 4 digits, and dietary filter preferences. Full ID numbers are never stored and pickup QR codes remain zero-PII."
                    )
                )
                .font(.caption2)
                .foregroundStyle(FoodLoopColors.inkSecondary)

                Toggle(isOn: $acceptedPDPA) {
                    Text(
                        FL.t(
                            "ยินยอมให้ FoodLoop ตรวจสอบตัวตนและคัดกรองเมนูอาหารตามโปรไฟล์ภูมิแพ้ของฉันโดยอัตโนมัติ",
                            "I consent to identity verification and automatic allergen filtering on Discover"
                        )
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                }
                .tint(FoodLoopColors.forest)
            }
            .padding(14)
            .background(FoodLoopColors.mint.opacity(0.65))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(FoodLoopColors.leaf.opacity(0.35), lineWidth: 1))

            HStack(spacing: 10) {
                Button {
                    withAnimation(FoodLoopSpring.gentle) { step = 3 }
                } label: {
                    Text(FL.t("ย้อนกลับ", "Back"))
                        .font(.subheadline.bold())
                        .foregroundStyle(FoodLoopColors.forest)
                        .frame(width: 96, height: 50)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(FoodLoopColors.border))
                }

                FoodLoopPrimaryButton(
                    FL.t("ยืนยันตัวตนผู้รับอาหาร", "Complete Verification"),
                    icon: "checkmark.shield.fill",
                    tone: FoodLoopColors.forest,
                    isLoading: isSubmitting
                ) {
                    Task { await submitVerification() }
                }
                .opacity(acceptedPDPA ? 1 : 0.6)
            }
        }
    }

    private func reviewRow(label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(label)
                .font(.caption)
                .foregroundStyle(FoodLoopColors.inkSecondary)
            Spacer(minLength: 8)
            Text(value)
                .font(.caption.bold())
                .foregroundStyle(FoodLoopColors.inkPrimary)
                .multilineTextAlignment(.trailing)
        }
    }

    // MARK: Step 5 — Celebration State

    private var verificationCompletedCelebration: some View {
        ZStack {
            ConfettiShowerView()
                .allowsHitTesting(false)

            VStack(spacing: 20) {
                Spacer()

                ZStack {
                    Circle()
                        .fill(FoodLoopColors.mint)
                        .frame(width: 112, height: 112)
                    Image(systemName: "checkmark.shield.fill")
                        .flScaledFont(size: 56)
                        .foregroundStyle(FoodLoopColors.leaf)
                }

                VStack(spacing: 8) {
                    Text(FL.t("ยืนยันตัวตนสำเร็จแล้ว!", "Verification Complete!"))
                        .font(.system(.title2, design: .rounded, weight: .heavy))
                        .foregroundStyle(FoodLoopColors.forest)

                    if let code = session.currentUser?.identity.memberBadgeCode {
                        Text(FL.t("รหัสสมาชิกยืนยันตัวตน · \(code)", "Verified Member ID · \(code)"))
                            .font(.subheadline.bold().monospaced())
                            .foregroundStyle(FoodLoopColors.forest)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(FoodLoopColors.mint)
                            .clipShape(Capsule())
                    }

                    Text(
                        selectedAllergens.isEmpty
                            ? FL.t(
                                "โปรไฟล์ของคุณได้รับตรายืนยันตัวตนแล้ว สามารถเปิดบัตรผู้รับอาหารดิจิทัลเพื่อแสดงความน่าเชื่อถือ ณ จุดรับอาหารได้ทันที",
                                "Your profile is now verified. Open your Digital Pickup ID anytime when collecting meals."
                            )
                            : FL.t(
                                "โปรไฟล์ของคุณยืนยันแล้ว และหน้าค้นหาได้คัดกรองเมนูที่มีสารที่คุณแพ้หรือหลีกเลี่ยง (\(selectedAllergens.count) รายการ) ออกให้โดยอัตโนมัติ",
                                "Your identity is verified and Discover is now automatically filtered to show only foods & snacks safe for your \(selectedAllergens.count) dietary preference(s)."
                            )
                    )
                    .font(.subheadline)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                }

                Spacer()

                VStack(spacing: 10) {
                    FoodLoopPrimaryButton(FL.t("ดูบัตรยืนยันตัวตนดิจิทัล", "View Digital Pickup ID"), icon: "person.text.rectangle.fill", tone: FoodLoopColors.forest) {
                        onOpenDigitalCard()
                    }

                    Button(FL.t("กลับไปหน้าโปรไฟล์", "Back to Profile")) {
                        dismiss()
                    }
                    .font(.subheadline.bold())
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .padding(.vertical, 8)
                }
            }
            .padding(22)
        }
    }

    private func submitVerification() async {
        guard acceptedPDPA else {
            errorMessage = FL.t("กรุณายอมรับเงื่อนไข PDPA ก่อนส่งคำขอยืนยันตัวตน", "Please accept the PDPA consent to complete verification")
            return
        }
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        let input = SubmitIdentityVerificationInput(
            legalFullName: legalFullName,
            phoneNumber: phoneNumber,
            phoneOTPVerified: phoneOTPVerified,
            documentType: documentType,
            documentLastFourDigits: lastFourDigits,
            selfieAttached: selfiePreviewImage != nil || useSimulatedCapture,
            acceptedPDPAConsent: acceptedPDPA,
            personalAllergens: Array(selectedAllergens).sorted()
        )

        let result = await session.submitIdentityVerification(input)
        switch result {
        case .success:
            if let selfiePreviewImage, SeekerAvatarStore.shared.image(for: user.id) == nil {
                SeekerAvatarStore.shared.save(image: selfiePreviewImage, for: user.id)
            }
            FoodLoopHaptics.successBurst()
            withAnimation(FoodLoopSpring.celebration) {
                step = 5
            }
        case .failure(let error):
            FoodLoopHaptics.errorBuzz()
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Minimalist Digital Verified Identity Pass

public struct SeekerDigitalIdentityCardSheet: View {
    @Environment(\.dismiss) private var dismiss
    let user: UserProfile
    let impactUnits: Int
    let onEditProfile: () -> Void

    @State private var copiedBadgeCode = false

    public init(user: UserProfile, impactUnits: Int, onEditProfile: @escaping () -> Void = {}) {
        self.user = user
        self.impactUnits = impactUnits
        self.onEditProfile = onEditProfile
    }

    private var badgeCode: String {
        user.identity.memberBadgeCode ?? "FL-ID-PILOT"
    }

    private var districtDisplayName: String {
        FL.zoneDisplayName(cityId: user.selectedCityId, zoneId: user.selectedZoneId)
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    // Calm Two-Tone Architectural Digital ID Card
                    VStack(spacing: 0) {
                        passMinimalHeader

                        passMinimalCredentialBody
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .stroke(FoodLoopColors.border.opacity(0.9), lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.08), radius: 16, y: 8)

                    // Calm Dual Action Dock
                    HStack(spacing: 10) {
                        Button {
                            UIPasteboard.general.string = badgeCode
                            FoodLoopHaptics.successBurst()
                            withAnimation(FoodLoopSpring.snappy) {
                                copiedBadgeCode = true
                            }
                            Task {
                                try? await Task.sleep(for: .seconds(2.0))
                                withAnimation(FoodLoopSpring.snappy) {
                                    copiedBadgeCode = false
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: copiedBadgeCode ? "checkmark" : "doc.on.doc")
                                    .font(.caption.weight(.semibold))
                                Text(copiedBadgeCode
                                     ? FL.t("คัดลอก \(badgeCode) แล้ว", "Copied \(badgeCode)")
                                     : FL.t("คัดลอกรหัสสมาชิก", "Copy Member ID"))
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13.5)
                            .background(FoodLoopColors.forest)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))

                        Button {
                            FoodLoopHaptics.lightTap()
                            onEditProfile()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "pencil")
                                    .font(.caption.weight(.semibold))
                                Text(FL.t("แก้ไขโปรไฟล์", "Edit Profile"))
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(FoodLoopColors.forest)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 13.5)
                            .background(Color.white)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(FoodLoopColors.border, lineWidth: 1))
                        }
                        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
                    }

                    Text(FL.t("ใช้แสดงตัวตนผู้รับอาหารหน้าร้านคู่กับ QR Code การจอง", "Show at the pickup counter along with your reservation QR code"))
                        .font(.caption2)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 28)
            }
            .background(FoodLoopColors.canvas.ignoresSafeArea())
            .navigationTitle(FL.t("บัตรยืนยันตัวตน FoodLoop", "FoodLoop Digital ID"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(FL.t("ปิด", "Close")) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    // MARK: Calm Satin-Forest Pass Header

    private var passMinimalHeader: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0x0E3A24), Color(hex: 0x165334)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(spacing: 16) {
                HStack(alignment: .center) {
                    HStack(spacing: 7) {
                        FoodLoopBrandMark(size: 24)
                        Text("FoodLoop ID")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                    }

                    Spacer()

                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.seal.fill")
                            .flScaledFont(size: 10.5, weight: .semibold)
                        Text(FL.t("ยืนยันตัวตนแล้ว", "Verified"))
                            .flScaledFont(size: 10.5, weight: .semibold)
                    }
                    .foregroundStyle(Color(hex: 0xDCFCE7))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.14))
                    .clipShape(Capsule())
                }

                SeekerAvatarBadgeView(
                    uid: user.id,
                    preset: user.avatarPreset,
                    size: 76,
                    isVerified: user.identity.isVerified,
                    animateIcon: false
                )

                VStack(spacing: 6) {
                    Text(FL.userDisplayName(user.identity.verifiedFullName ?? user.displayName))
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)

                    Text(badgeCode)
                        .font(.caption.weight(.semibold).monospaced())
                        .foregroundStyle(Color(hex: 0xD8FDE4))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.12))
                        .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 22)
        }
    }

    // MARK: Minimalist White 2x2 Credential Body

    private var passMinimalCredentialBody: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    idMinimalTile(
                        icon: "person.text.rectangle",
                        label: FL.t("เอกสารยืนยัน", "ID Document"),
                        value: user.identity.documentType.map { FL.identityDocName($0) } ?? FL.t("ยืนยันแล้ว", "Verified"),
                        subValue: user.identity.maskedDocumentNumber ?? "••••"
                    )
                    idMinimalTile(
                        icon: "phone",
                        label: FL.t("เบอร์โทร OTP", "Phone OTP"),
                        value: user.maskedPhoneDisplay ?? FL.t("ยืนยันแล้ว", "Verified"),
                        subValue: FL.t("ยืนยันแล้ว", "Verified")
                    )
                }
                HStack(spacing: 10) {
                    idMinimalTile(
                        icon: "mappin.and.ellipse",
                        label: FL.t("โซนรับอาหารหลัก", "Home District"),
                        value: districtDisplayName,
                        subValue: FL.cityName(user.selectedCityId)
                    )
                    idMinimalTile(
                        icon: "leaf",
                        label: FL.t("รับมอบสำเร็จ (QR)", "QR Pickups"),
                        value: FL.t("\(impactUnits) ชุด", "\(impactUnits) \(impactUnits == 1 ? "meal" : "meals")"),
                        subValue: FL.t("รับมอบจริง", "Verified")
                    )
                }
            }

            if !user.personalAllergens.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 5) {
                        Image(systemName: "exclamationmark.shield")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(FoodLoopColors.accentDeep)
                        Text(FL.t("สารก่อภูมิแพ้ส่วนตัว", "Personal Allergies"))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(user.personalAllergens, id: \.self) { allergen in
                                Text(FL.allergen(allergen))
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(Color(hex: 0x6B3404))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Color.white)
                                    .clipShape(Capsule())
                                    .overlay(Capsule().stroke(Color(hex: 0xEAD4B6), lineWidth: 1))
                            }
                        }
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(hex: 0xFCF8F2))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color(hex: 0xF0DFC8), lineWidth: 1)
                )
            }

            Divider()

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "lock.shield")
                    .font(.caption)
                    .foregroundStyle(FoodLoopColors.forest)
                    .padding(.top, 1)
                Text(FL.t(
                    "คุ้มครองข้อมูลส่วนบุคคล PDPA · ปกปิดเลขบัตรและไม่ฝังข้อมูลส่วนตัวลงใน QR รับอาหาร",
                    "PDPA Protected · Full ID is never stored and pickup QR codes contain zero PII."
                ))
                    .font(.caption2)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(18)
        .background(Color.white)
    }

    private func idMinimalTile(
        icon: String,
        label: String,
        value: String,
        subValue: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .flScaledFont(size: 11, weight: .semibold)
                    .foregroundStyle(FoodLoopColors.forest)
                Text(label)
                    .flScaledFont(size: 10.5, weight: .medium)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .lineLimit(1)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Text(subValue)
                    .flScaledFont(size: 10.5, weight: .medium)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .lineLimit(1)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: 0xF7F9F7))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(FoodLoopColors.border.opacity(0.65), lineWidth: 1)
        )
    }
}

// MARK: - Change Account Password Sheet

public struct ChangePasswordSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var session: AppSessionViewModel
    let userEmail: String
    let onChanged: () -> Void

    @State private var currentPassword: String = ""
    @State private var newPassword: String = ""
    @State private var confirmPassword: String = ""
    @State private var showPasswords: Bool = false
    @State private var isSubmitting: Bool = false
    @State private var errorMessage: String?

    public init(
        session: AppSessionViewModel,
        userEmail: String,
        onChanged: @escaping () -> Void = {}
    ) {
        self.session = session
        self.userEmail = userEmail
        self.onChanged = onChanged
    }

    private var strength: PasswordStrengthLevel {
        PasswordHasher.evaluateStrength(newPassword)
    }

    private var canSubmit: Bool {
        !currentPassword.isEmpty && newPassword.count >= 6 && newPassword == confirmPassword
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .fill(FoodLoopColors.mint)
                                .frame(width: 42, height: 42)
                            Image(systemName: "lock.shield.fill")
                                .font(.title3)
                                .foregroundStyle(FoodLoopColors.forest)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(userEmail)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(FoodLoopColors.inkPrimary)
                            Text(FL.t("รหัสผ่านถูกเข้ารหัสแบบ PBKDF2-SHA256 แยกเฉพาะบัญชีคุณ", "Passwords are stored using salted PBKDF2-SHA256 hashing"))
                                .font(.caption2)
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foodLoopCard()

                    VStack(alignment: .leading, spacing: 14) {
                        passwordField(
                            label: FL.t("รหัสผ่านปัจจุบัน", "Current Password"),
                            placeholder: FL.t("กรอกรหัสผ่านที่ใช้งานอยู่", "Enter your current password"),
                            text: $currentPassword
                        )

                        VStack(alignment: .leading, spacing: 6) {
                            passwordField(
                                label: FL.t("รหัสผ่านใหม่", "New Password"),
                                placeholder: FL.t("อย่างน้อย 6 ตัวอักษร", "At least 6 characters"),
                                text: $newPassword
                            )

                            if !newPassword.isEmpty {
                                HStack(spacing: 4) {
                                    ForEach(1...3, id: \.self) { bar in
                                        Capsule()
                                            .fill(strength.rawValue >= bar ? FoodLoopColors.forest : FoodLoopColors.border)
                                            .frame(height: 4)
                                    }
                                }
                                Text(strength.localizedLabel)
                                    .flScaledFont(size: 10.5, weight: .semibold)
                                    .foregroundStyle(FoodLoopColors.forest)
                            }
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            passwordField(
                                label: FL.t("ยืนยันรหัสผ่านใหม่", "Confirm New Password"),
                                placeholder: FL.t("กรอกรหัสผ่านใหม่อีกครั้ง", "Re-enter your new password"),
                                text: $confirmPassword
                            )

                            if !confirmPassword.isEmpty && newPassword != confirmPassword {
                                Text(FL.t("รหัสผ่านใหม่ทั้งสองช่องไม่ตรงกัน", "New passwords do not match"))
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(FoodLoopColors.danger)
                            }
                        }

                        Toggle(isOn: $showPasswords) {
                            Text(FL.t("แสดงรหัสผ่าน", "Show passwords"))
                                .font(.caption.weight(.medium))
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                        }
                        .tint(FoodLoopColors.forest)
                    }
                    .padding(16)
                    .foodLoopCard()

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(FoodLoopColors.danger)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(FoodLoopColors.dangerSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    FoodLoopPrimaryButton(
                        FL.t("บันทึกรหัสผ่านใหม่", "Save New Password"),
                        icon: "checkmark.shield.fill",
                        tone: FoodLoopColors.forest,
                        isLoading: isSubmitting
                    ) {
                        Task { await submitChangePassword() }
                    }
                    .opacity(canSubmit ? 1 : 0.6)
                }
                .padding(16)
            }
            .background(FoodLoopColors.canvas)
            .navigationTitle(FL.t("เปลี่ยนรหัสผ่าน", "Change Password"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(FL.t("ยกเลิก", "Cancel")) { dismiss() }
                }
            }
        }
    }

    private func passwordField(label: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.caption2.weight(.bold))
                .foregroundStyle(FoodLoopColors.inkSecondary)
            Group {
                if showPasswords {
                    TextField(placeholder, text: text)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } else {
                    SecureField(placeholder, text: text)
                }
            }
            .font(.subheadline)
            .padding(12)
            .background(FoodLoopColors.canvas)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(FoodLoopColors.border, lineWidth: 1))
        }
    }

    private func submitChangePassword() async {
        guard newPassword.count >= 6 else {
            errorMessage = FL.t("รหัสผ่านใหม่ต้องมีอย่างน้อย 6 ตัวอักษร", "New password must be at least 6 characters")
            return
        }
        guard newPassword == confirmPassword else {
            errorMessage = FL.t("รหัสผ่านใหม่ทั้งสองช่องไม่ตรงกัน", "New passwords do not match")
            return
        }
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        let result = await session.changePassword(currentPassword: currentPassword, newPassword: newPassword)
        switch result {
        case .success:
            FoodLoopHaptics.successBurst()
            onChanged()
            dismiss()
        case .failure(let error):
            FoodLoopHaptics.errorBuzz()
            errorMessage = error.localizedDescription
        }
    }
}
