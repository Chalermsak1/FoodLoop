import SwiftUI

// MARK: - Interactive Dynamic Island & Lock Screen Preview Sheet (Optional Debug / Showcase View)

public struct DynamicIslandShowcaseSheet: View {
    public enum IslandPresentationMode: String, CaseIterable, Identifiable {
        case compact
        case expanded
        case minimal

        public var id: String { rawValue }

        @MainActor
        var title: String {
            switch self {
            case .compact: return FL.t("แบบย่อ", "Compact")
            case .expanded: return FL.t("แบบขยาย", "Expanded")
            case .minimal: return FL.t("มินิมอล", "Minimal")
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let reservation: Reservation
    let etaMinutes: Int?

    @State private var liveManager = PickupLiveActivityManager.shared
    @State private var simStore = FoodPreparationSimulationStore.shared
    @State private var islandMode: IslandPresentationMode = .expanded
    @State private var isStarting = false

    public init(reservation: Reservation, etaMinutes: Int?) {
        self.reservation = reservation
        self.etaMinutes = etaMinutes
    }

    private var currentStage: FoodPreparationStage {
        simStore.stage(for: reservation)
    }

    private var isTracked: Bool {
        liveManager.isTracking(reservationId: reservation.id)
    }

    private var attributes: FoodLoopPickupActivityAttributes {
        PickupLiveActivityManager.makeAttributes(for: reservation)
    }

    private var contentState: FoodLoopPickupActivityAttributes.ContentState {
        PickupLiveActivityManager.makeContentState(
            for: reservation,
            stage: currentStage,
            etaMinutes: etaMinutes
        )
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    // 1. Hardware Dynamic Island Interactive Stage
                    VStack(spacing: 14) {
                        HStack {
                            Label(
                                FL.t("ตัวอย่าง Dynamic Island (ActivityKit)", "Dynamic Island Preview (ActivityKit)"),
                                systemImage: "iphone.gen3"
                            )
                            .font(.subheadline.bold())
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                            Spacer()
                            if isTracked {
                                HStack(spacing: 4) {
                                    PulsingLiveDot(color: FoodLoopColors.leaf, size: 6.5)
                                        .frame(width: 10, height: 10)
                                    Text(FL.t("สด", "LIVE"))
                                        .flScaledFont(size: 10, weight: .heavy)
                                        .foregroundStyle(FoodLoopColors.forest)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(FoodLoopColors.mint)
                                .clipShape(Capsule())
                            }
                        }

                        // Segmented Mode Picker: Compact / Expanded / Minimal
                        Picker(FL.t("รูปแบบ Dynamic Island", "Dynamic Island Mode"), selection: $islandMode) {
                            ForEach(IslandPresentationMode.allCases) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)

                        // Realistic iPhone Pro Top Screen Canvas hosting the live Island pill
                        iPhoneDynamicIslandCanvas
                    }
                    .padding(16)
                    .background(FoodLoopColors.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(FoodLoopColors.border, lineWidth: 1)
                    )

                    // 2. Lock Screen & StandBy Live Activity Preview
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label(
                                FL.t("หน้าจอล็อก & StandBy", "Lock Screen & StandBy"),
                                systemImage: "lock.iphone"
                            )
                            .font(.subheadline.bold())
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                            Spacer()
                            Text("WidgetKit")
                                .font(.caption2.bold().monospaced())
                                .foregroundStyle(FoodLoopColors.forest)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(FoodLoopColors.mint)
                                .clipShape(Capsule())
                        }

                        FoodLoopLockScreenBannerView(
                            attributes: attributes,
                            state: contentState
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .stroke(FoodLoopLiveActivityPalette.luminousMint.opacity(0.28), lineWidth: 1)
                        )
                        .shadow(color: FoodLoopLiveActivityPalette.deepForest.opacity(0.20), radius: 14, y: 6)
                    }
                    .padding(16)
                    .background(FoodLoopColors.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(FoodLoopColors.border, lineWidth: 1)
                    )

                    // 3. Interactive 5-Step Kitchen Stage Scrubber (Syncs to REAL OS Live Activity!)
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Label(
                                FL.t("ทดลองเปลี่ยนสถานะแบบเรียลไทม์", "Interactive Stage Sync"),
                                systemImage: "slider.horizontal.3"
                            )
                            .font(.subheadline.bold())
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                            Spacer()
                            Text("\(currentStage.rawValue + 1)/5")
                                .font(.caption.bold().monospacedDigit())
                                .foregroundStyle(FoodLoopColors.forest)
                        }

                        Text(
                            FL.t(
                                "แตะเลือกแต่ละขั้นตอนเพื่อดูการเปลี่ยนสถานะบน Dynamic Island และหน้าจอล็อกทันที (ซิงก์กับ Live Activity จริงเมื่อเปิดใช้งาน)",
                                "Tap any stage to preview transitions instantly — automatically synced to your live iOS Dynamic Island when pinned."
                            )
                        )
                        .font(.caption)
                        .foregroundStyle(FoodLoopColors.inkSecondary)

                        HStack(spacing: 6) {
                            ForEach(FoodPreparationStage.allCases) { step in
                                let isSelected = step == currentStage
                                let activityStage = FoodLoopPickupActivityStage(rawValue: step.rawValue) ?? .orderReceived
                                Button {
                                    FoodLoopHaptics.selectionTick()
                                    withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : FoodLoopSpring.snappy) {
                                        simStore.setStage(step, for: reservation.id)
                                    }
                                } label: {
                                    VStack(spacing: 5) {
                                        Image(systemName: activityStage.systemImage)
                                            .font(.caption.bold())
                                        Text(activityStage.stepMicroLabel(isThai: !FL.isEnglish))
                                            .flScaledFont(size: 10, weight: isSelected ? .heavy : .semibold)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.75)
                                    }
                                    .foregroundStyle(isSelected ? .white : FoodLoopColors.forest)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(isSelected ? FoodLoopColors.forest : FoodLoopColors.mint.opacity(0.65))
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
                            }
                        }
                    }
                    .padding(16)
                    .background(FoodLoopColors.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(FoodLoopColors.border, lineWidth: 1)
                    )

                    // 4. Zero-PII & Apple Native Architecture Badges
                    VStack(alignment: .leading, spacing: 8) {
                        Text(FL.t("มาตรฐานความปลอดภัย & เทคโนโลยี Apple", "Zero-PII Privacy & Native Apple Stack"))
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(FoodLoopColors.inkSecondary)

                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                            featureBadge(
                                icon: "lock.shield.fill",
                                title: FL.t("ไม่แสดงข้อมูลส่วนตัว", "Zero-PII Lock Screen")
                            )
                            featureBadge(
                                icon: "qrcode.viewfinder",
                                title: FL.t("แตะเปิด QR ออฟไลน์ทันที", "1-Tap Offline QR Link")
                            )
                            featureBadge(
                                icon: "timer",
                                title: FL.t("นับถอยหลัง 1Hz ประหยัดแบต", "Native 1Hz OS Timer")
                            )
                            featureBadge(
                                icon: "globe",
                                title: FL.t("เปลี่ยนภาษา ไทย/EN สด", "Live TH / EN Sync")
                            )
                        }
                    }
                    .padding(14)
                    .background(FoodLoopColors.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(FoodLoopColors.border, lineWidth: 1)
                    )

                    // 5. Real OS ActivityKit Launch / Update / Stop CTA
                    VStack(spacing: 10) {
                        Button {
                            FoodLoopHaptics.successBurst()
                            Task {
                                isStarting = true
                                defer { isStarting = false }
                                _ = await liveManager.startOrUpdate(
                                    for: reservation,
                                    stage: currentStage,
                                    etaMinutes: etaMinutes
                                )
                            }
                        } label: {
                            HStack(spacing: 8) {
                                if isStarting {
                                    ProgressView().tint(.white)
                                } else {
                                    Image(systemName: isTracked ? "arrow.triangle.2.circlepath" : "platter.filled.top.iphone")
                                        .font(.subheadline.bold())
                                }
                                Text(
                                    isTracked
                                        ? FL.t("ซิงก์ Live Activity บน iPhone ตอนนี้", "Sync Live Activity on iPhone Now")
                                        : FL.t("เปิด Live Activity จริงบน Dynamic Island", "Start Real Live Activity on Dynamic Island")
                                )
                                .font(.subheadline.weight(.heavy))
                                .lineLimit(1)
                                .minimumScaleFactor(0.82)
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(
                                LinearGradient(
                                    colors: [FoodLoopColors.forest, FoodLoopColors.leaf],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .clipShape(Capsule())
                            .shadow(color: FoodLoopColors.forest.opacity(0.24), radius: 10, y: 4)
                        }
                        .disabled(isStarting)
                        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))

                        if isTracked {
                            Button(role: .destructive) {
                                FoodLoopHaptics.lightTap()
                                Task {
                                    await liveManager.endActivity(
                                        forReservationId: reservation.id,
                                        finalStatus: .cancelled,
                                        immediate: true
                                    )
                                }
                            } label: {
                                Text(FL.t("ปิด Live Activity นี้", "End This Live Activity"))
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(FoodLoopColors.danger)
                                    .padding(.vertical, 6)
                            }
                        }

                        if let note = liveManager.lastStatusNote, !note.isEmpty {
                            Text(note)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(FoodLoopColors.forest)
                                .multilineTextAlignment(.center)
                        }
                    }
                }
                .padding(16)
            }
            .background(FoodLoopColors.canvas)
            .navigationTitle(FL.t("Dynamic Island Tracker", "Dynamic Island Tracker"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(FL.t("เสร็จสิ้น", "Done")) {
                        dismiss()
                    }
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(FoodLoopColors.forest)
                }
            }
        }
    }

    private var iPhoneDynamicIslandCanvas: some View {
        ZStack(alignment: .top) {
            // Subtle iOS wallpaper gradient backdrop inside a sleek mock iPhone bezel
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(hex: 0x10271C),
                            Color(hex: 0x1C4B33),
                            Color(hex: 0x0E2118)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(Color.black.opacity(0.65), lineWidth: 4)
                )

            VStack(spacing: 12) {
                // Status Bar with Time & Hardware Signal Icons flanking the Dynamic Island
                HStack(alignment: .top) {
                    Text("9:41")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 48, alignment: .leading)
                        .padding(.top, 5)

                    Spacer()

                    if islandMode == .compact {
                        compactIslandPill
                    } else if islandMode == .minimal {
                        minimalIslandPills
                    }

                    Spacer()

                    HStack(spacing: 4) {
                        Image(systemName: "cellularbars")
                        Image(systemName: "wifi")
                        Image(systemName: "battery.100percent")
                    }
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 56, alignment: .trailing)
                    .padding(.top, 6)
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)

                if islandMode == .expanded {
                    expandedIslandCard
                        .padding(.horizontal, 12)
                        .transition(.scale(scale: 0.92).combined(with: .opacity))
                } else {
                    Text(
                        islandMode == .compact
                            ? FL.t("แตะค้างที่ Dynamic Island เพื่อขยายดูรายละเอียดและปุ่มเปิด QR", "Long-press Dynamic Island to expand progress & QR shortcut")
                            : FL.t("โหมด Minimal เมื่อมี 2 Live Activities ทำงานพร้อมกัน", "Minimal ring shown when two Live Activities run together")
                    )
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                }
            }
            .padding(.bottom, 18)
        }
        .frame(minHeight: islandMode == .expanded ? 228 : 136)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : FoodLoopSpring.bouncy, value: islandMode)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : FoodLoopSpring.snappy, value: currentStage)
    }

    private var compactIslandPill: some View {
        HStack(spacing: 16) {
            FoodLoopDynamicIslandCompactLeading(state: contentState)
            Circle()
                .fill(Color.white.opacity(0.08))
                .frame(width: 10, height: 10)
            FoodLoopDynamicIslandCompactTrailing(
                attributes: attributes,
                state: contentState
            )
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.black)
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .stroke(FoodLoopLiveActivityPalette.luminousMint.opacity(0.45), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 8, y: 4)
    }

    private var minimalIslandPills: some View {
        HStack(spacing: 8) {
            Capsule()
                .fill(Color.black)
                .frame(width: 96, height: 32)
                .overlay(
                    HStack(spacing: 6) {
                        Image(systemName: "waveform")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white.opacity(0.45))
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                )

            FoodLoopDynamicIslandMinimalView(state: contentState)
                .padding(5)
                .background(Color.black)
                .clipShape(Circle())
                .overlay(
                    Circle()
                        .stroke(FoodLoopLiveActivityPalette.luminousMint.opacity(0.55), lineWidth: 1)
                )
        }
    }

    private var expandedIslandCard: some View {
        VStack(spacing: 10) {
            HStack(alignment: .center) {
                FoodLoopDynamicIslandExpandedLeading(
                    attributes: attributes,
                    state: contentState
                )
                Spacer(minLength: 6)
                FoodLoopDynamicIslandExpandedTrailing(
                    attributes: attributes,
                    state: contentState
                )
            }

            FoodLoopDynamicIslandExpandedCenter(state: contentState)
                .frame(maxWidth: .infinity)

            FoodLoopDynamicIslandExpandedBottom(
                attributes: attributes,
                state: contentState,
                enableInteractiveLink: false
            )
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Color.black)
        .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .stroke(FoodLoopLiveActivityPalette.luminousMint.opacity(0.42), lineWidth: 1.1)
        )
        .shadow(color: .black.opacity(0.55), radius: 14, y: 8)
    }

    private func featureBadge(icon: String, title: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.caption.bold())
                .foregroundStyle(FoodLoopColors.forest)
            Text(title)
                .flScaledFont(size: 11, weight: .semibold)
                .foregroundStyle(FoodLoopColors.inkPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(FoodLoopColors.canvas)
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}
