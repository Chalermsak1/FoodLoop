import SwiftUI

/// Hidden in the 100% English Student App Challenge submission build.
public struct FoodLoopLanguageTogglePill: View {
    var compact: Bool = true

    public init(compact: Bool = true) {
        self.compact = compact
    }

    public var body: some View {
        EmptyView()
    }
}

/// Sleek 1-tap Seeker ↔ Merchant role switcher for the 3-minute evaluation experience.
/// Only shown when running the local pilot showcase engine OR when the authenticated user has
/// server-verified provider access (strictly honoring zero client-side role elevation).
public struct JudgeRoleQuickSwitchPill: View {
    @Bindable var session: AppSessionViewModel

    public init(session: AppSessionViewModel) {
        self.session = session
    }

    public var body: some View {
        if session.canUseInstantRoleQuickSwitch {
            let isInProvider = session.activeWorkspace == .provider
            Button {
                FoodLoopHaptics.mediumTap()
                Task {
                    await session.quickSwitchWorkspace(to: isInProvider ? .seeker : .provider)
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: isInProvider ? "bag.fill" : "storefront.fill")
                        .flScaledFont(size: 10.5, weight: .bold, maxSize: 13)
                    Text(
                        isInProvider
                            ? FL.t("ผู้รับ", "Diner")
                            : FL.t("ร้านค้า", "Merchant")
                    )
                    .font(.caption.weight(.bold))
                    .lineLimit(1)
                    Image(systemName: "arrow.left.arrow.right")
                        .flScaledFont(size: 8.5, weight: .bold, maxSize: 11)
                        .opacity(0.75)
                }
                .foregroundStyle(FoodLoopColors.forest)
                .padding(.horizontal, 8.5)
                .padding(.vertical, 6)
                .background(FoodLoopColors.surface)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(FoodLoopColors.forest.opacity(0.20), lineWidth: 1))
                .shadow(color: FoodLoopColors.forest.opacity(0.06), radius: 5, y: 2)
            }
            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
            .disabled(session.isAuthBusy)
            .fixedSize()
            .accessibilityLabel(
                isInProvider
                    ? FL.t("สลับไปมุมมองผู้รับอาหาร", "Switch to Diner view")
                    : FL.t("สลับไปมุมมองร้านค้า", "Switch to Merchant view")
            )
            .accessibilityHint(
                FL.t(
                    "สลับมุมมองระหว่างผู้รับอาหารและร้านค้าได้ทันทีเพื่อทดสอบระบบครบวงจร",
                    "Instantly switches between Diner and Merchant workspaces sharing live orders"
                )
            )
        }
    }
}

/// Clean minimalist card placed in Profile & Merchant Settings giving judges and bilingual users
/// 1-tap control over Workspace Role, Display Language (TH/EN), and TipKit Guided Walkthrough replay.
public struct WorkspaceAndLanguageControlCard: View {
    @Bindable var session: AppSessionViewModel
    private var langManager = FoodLoopLanguageManager.shared
    @State private var biometricManager = BiometricSecurityManager.shared
    @State private var pushService = FoodLoopPushNotificationService.shared
    @State private var pickupNotif = PickupNotificationManager.shared
    @State private var didResetTips = false
    @State private var showAboutCredits = false

    public init(session: AppSessionViewModel) {
        self.session = session
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "slider.horizontal.2.square.on.square")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FoodLoopColors.forest)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Workspace & Preferences")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text("Instant Diner ↔ Merchant switch & on-device controls")
                        .font(.caption2)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                }
                Spacer()
            }

            if session.canUseInstantRoleQuickSwitch {
                HStack(spacing: 6) {
                    roleSegmentButton(
                        mode: .seeker,
                        icon: "bag.fill",
                        title: FL.t("ผู้รับอาหาร", "Diner")
                    )
                    roleSegmentButton(
                        mode: .provider,
                        icon: "storefront.fill",
                        title: FL.t("ร้านค้าพันธมิตร", "Merchant")
                    )
                }
                .padding(4)
                .background(FoodLoopColors.surfaceElevated)
                .clipShape(Capsule())
            }

            Divider()

            Toggle(isOn: $biometricManager.isDigitalIDLockEnabled) {
                HStack(spacing: 7) {
                    Image(systemName: biometricManager.biometrySystemImage)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FoodLoopColors.forest)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(FL.t("ล็อกบัตรยืนยันตัวตนด้วย \(biometricManager.biometryDisplayName)", "Protect Digital ID with \(biometricManager.biometryDisplayName)"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                        Text(FL.t("ใช้ Apple LocalAuthentication ก่อนเปิดบัตรดิจิทัล", "Requires LocalAuthentication before unlocking your ID pass"))
                            .flScaledFont(size: 10, weight: .medium)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                    }
                }
            }
            .tint(FoodLoopColors.forest)

            Divider()

            HStack(spacing: 10) {
                HStack(spacing: 7) {
                    Image(systemName: pickupNotif.isAuthorized ? "bell.badge.fill" : "bell.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(pickupNotif.isAuthorized ? FoodLoopColors.leaf : FoodLoopColors.forest)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Local Pickup Alerts")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                        Text(
                            pickupNotif.isAuthorized
                                ? "Enabled for pickup reminders, waitlists & flash markdowns"
                                : "Get local on-device reminders before pickup cutoff"
                        )
                        .flScaledFont(size: 10, weight: .medium)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                    }
                }
                Spacer()
                if pickupNotif.isAuthorized {
                    Text(FL.t("เปิดแล้ว", "On"))
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(FoodLoopColors.leaf)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(FoodLoopColors.mint)
                        .clipShape(Capsule())
                } else {
                    Button {
                        FoodLoopHaptics.lightTap()
                        Task {
                            let granted = await pushService.requestAuthorizationAndRegister()
                            if granted, let uid = session.currentUser?.id {
                                await pushService.syncDeviceRegistration(forUid: uid)
                            }
                        }
                    } label: {
                        Text(FL.t("เปิดแจ้งเตือน", "Enable"))
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(FoodLoopColors.forest)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            Divider()

            Button {
                FoodLoopHaptics.lightTap()
                FoodLoopTipKitManager.resetAllTips()
                withAnimation(FoodLoopSpring.snappy) {
                    didResetTips = true
                }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: didResetTips ? "checkmark.circle.fill" : "lightbulb.min.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(didResetTips ? FoodLoopColors.leaf : FoodLoopColors.forest)
                    Text(
                        didResetTips
                            ? FL.t("รีเซ็ตคำแนะนำ TipKit เรียบร้อยแล้ว", "Guided TipKit tips reset")
                            : FL.t("แสดงคำแนะนำการใช้งาน (TipKit) อีกครั้ง", "Replay Guided Walkthrough Tips (TipKit)")
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FoodLoopColors.forest)
                    Spacer()
                    Image(systemName: "arrow.counterclockwise")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                }
            }
            .buttonStyle(.plain)

            Divider()

            Button {
                FoodLoopHaptics.lightTap()
                showAboutCredits = true
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "info.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FoodLoopColors.forest)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("About FoodLoop & Credits")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                        Text("Native Apple frameworks, offline design & attributions")
                            .flScaledFont(size: 10, weight: .medium)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                }
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .foodLoopCard()
        .sheet(isPresented: $showAboutCredits) {
            FoodLoopAboutAndCreditsSheet()
        }
    }

    private func roleSegmentButton(
        mode: ActiveWorkspaceMode,
        icon: String,
        title: String
    ) -> some View {
        let isActive = session.activeWorkspace == mode
        return Button {
            guard !isActive else { return }
            FoodLoopHaptics.mediumTap()
            Task {
                await session.quickSwitchWorkspace(to: mode)
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption.weight(.semibold))
                Text(title)
                    .font(.caption.weight(.bold))
                    .lineLimit(1)
            }
            .foregroundStyle(isActive ? .white : FoodLoopColors.forest.opacity(0.8))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8.5)
            .background(isActive ? FoodLoopColors.forest : Color.clear)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(session.isAuthBusy)
    }
}
