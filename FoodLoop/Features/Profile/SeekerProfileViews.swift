import PhotosUI
import SwiftUI
import TipKit
import UIKit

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
    @State private var showRewardsClubSheet = false
    @State private var showLuckyBoxSheet = false
    @State private var rewardsStore = FoodLoopRewardsStore.shared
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

                            // 1b. FoodLoop Rescue Club & Daily Streak Passport Entry
                            profileRescueClubCard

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

                        // 5b. Warm Silk Light ↔ Midnight Botanical Dark Appearance Mode
                        AppearanceModeSwitcherCard()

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
                                        .background(FoodLoopColors.surface)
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
            .sheet(isPresented: $showRewardsClubSheet) {
                RescueRewardsClubSheet(
                    onOpenLuckyBox: { showLuckyBoxSheet = true },
                    onExploreDeals: {}
                )
            }
            .sheet(isPresented: $showLuckyBoxSheet) {
                DailyLuckyBoxSheet {}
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

    private var profileRescueClubCard: some View {
        Button {
            FoodLoopHaptics.lightTap()
            showRewardsClubSheet = true
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(FoodLoopColors.marigoldGoldGradient)
                        .frame(width: 46, height: 46)
                        .shadow(color: FoodLoopColors.marigold.opacity(0.32), radius: 6, y: 2)
                    Image(systemName: "flame.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 2.5) {
                    HStack(spacing: 6) {
                        Text(rewardsStore.currentTier.localizedTitle)
                            .font(.subheadline.weight(.heavy))
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                        Text("\(rewardsStore.ecoPoints) pts")
                            .font(.caption2.weight(.heavy))
                            .foregroundStyle(FoodLoopColors.forest)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(FoodLoopColors.mint)
                            .clipShape(Capsule())
                    }
                    Text(
                        FL.t(
                            "เข้าแอปต่อเนื่อง \(rewardsStore.streakDays) วัน · ประหยัดรวม \(THBFormatter.format(satang: rewardsStore.totalSavedSatang))",
                            "\(rewardsStore.streakDays)-day streak · Saved \(THBFormatter.format(satang: rewardsStore.totalSavedSatang)) total"
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .lineLimit(1)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right.circle.fill")
                    .font(.title3)
                    .foregroundStyle(FoodLoopColors.forest)
            }
            .padding(14)
            .background(FoodLoopColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(FoodLoopColors.marigold.opacity(0.35), lineWidth: 1.2)
            )
            .shadow(color: FoodLoopColors.forestDeep.opacity(0.06), radius: 10, y: 4)
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.98, enableHaptic: false))
    }

    // MARK: - 1. Minimalist Member & Identity Hero Card

    private func memberIdentityHeroCard(_ user: UserProfile) -> some View {
        let isVerified = user.identity.isVerified
        return ZStack {
            // Signature Botanical Emerald-to-Jade backdrop with subtle sunlit marigold radial glow
            FoodLoopColors.emeraldSignatureGradient

            Circle()
                .fill(FoodLoopColors.marigold.opacity(isVerified ? 0.24 : 0.16))
                .frame(width: 210, height: 210)
                .blur(radius: 44)
                .offset(x: 110, y: -70)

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
                    iconBg: FoodLoopColors.mint,
                    iconColor: FoodLoopColors.forest,
                    title: FL.t("โซนรับอาหารหลัก", "Home District"),
                    value: user.selectedZoneId != nil
                        ? FL.zoneDisplayName(cityId: user.selectedCityId, zoneId: user.selectedZoneId)
                        : FL.t("ทุกโซนในกรุงเทพฯ", "All Bangkok")
                )
                preferenceBentoTile(
                    icon: "phone.fill",
                    iconBg: Color.adaptive(lightHex: 0xEDF4FA, darkHex: 0x162A3E),
                    iconColor: Color.adaptive(lightHex: 0x1D5E87, darkHex: 0x7DD3FC),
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
                        .background(FoodLoopColors.surface)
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
                                        .foregroundStyle(FoodLoopColors.accentDeep)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(FoodLoopColors.surface)
                                .clipShape(Capsule())
                                .overlay(
                                    Capsule()
                                        .stroke(FoodLoopColors.accent.opacity(0.35), lineWidth: 1)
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
            .background(FoodLoopColors.cream.opacity(0.55))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(FoodLoopColors.accent.opacity(0.28), lineWidth: 1)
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
        .background(FoodLoopColors.surfaceElevated)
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

struct DietaryAllergenSelectorCard: View {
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
