import SwiftUI

// MARK: - Merchant Live Kitchen Order Queue (KDS) — Shared Across iPhone & iPad

/// Real-time Merchant Kitchen Display System (KDS) allowing store staff to filter incoming orders
/// by prep stage, batch-accept new orders, advance items from kitchen prep to counter-ready
/// (pushing alerts to recipients), and jump directly into QR handover verification.
public struct MerchantLiveKDSBoardView: View {
    public enum KDSFilter: String, CaseIterable, Identifiable {
        case all = "ทั้งหมด"
        case incoming = "เข้าใหม่"
        case preparing = "กำลังเตรียม"
        case ready = "พร้อมรับ"

        public var id: String { rawValue }

        @MainActor
        var localizedTitle: String {
            switch self {
            case .all: return FL.t("ทั้งหมด", "All")
            case .incoming: return FL.t("เข้าใหม่", "Incoming")
            case .preparing: return FL.t("กำลังเตรียม", "Preparing")
            case .ready: return FL.t("พร้อมรับ", "Ready")
            }
        }
    }

    @Bindable var session: AppSessionViewModel
    @Bindable var workspaceVM: ProviderWorkspaceViewModel
    let onOpenScanner: (() -> Void)?

    @State private var selectedFilter: KDSFilter = .all
    @State private var simStore = FoodPreparationSimulationStore.shared
    @State private var engagement = DinerEngagementStore.shared
    @State private var paymentManager = PromptPayPaymentManager.shared
    @State private var simulationTarget: Reservation?
    @State private var noShowConfirmTarget: Reservation?
    @State private var confirmingHandoverId: String?
    @State private var isBatchSelectionMode: Bool = false
    @State private var selectedOrderIds: Set<String> = []
    @State private var isRunningBatchUpdate: Bool = false
    @State private var scanningSafetyOrderId: String?
    @State private var toastText: String?
    @State private var toastAllowsUndo: Bool = false

    public init(
        session: AppSessionViewModel,
        workspaceVM: ProviderWorkspaceViewModel,
        onOpenScanner: (() -> Void)? = nil
    ) {
        self.session = session
        self.workspaceVM = workspaceVM
        self.onOpenScanner = onOpenScanner
    }

    private var activeProviderId: String {
        session.myProvider?.id ?? ""
    }

    private var stageCounts: (incoming: Int, preparing: Int, ready: Int) {
        workspaceVM.kdsStageCounts(simStore: simStore)
    }

    private var detailedCounts: (incoming: Int, preparing: Int, safetyChecked: Int, ready: Int) {
        workspaceVM.kdsDetailedStageCounts(simStore: simStore)
    }

    private var batchEligibleFilteredOrders: [Reservation] {
        filteredOrders.filter { simStore.stage(for: $0).rawValue < FoodPreparationStage.readyAtCounter.rawValue }
    }

    private var totalAdvanceableCount: Int {
        detailedCounts.incoming + detailedCounts.preparing + detailedCounts.safetyChecked
    }

    private var filteredOrders: [Reservation] {
        let pending = workspaceVM.pendingReservations.sorted { $0.pickupEndAt < $1.pickupEndAt }
        switch selectedFilter {
        case .all:
            return pending
        case .incoming:
            return pending.filter { simStore.stage(for: $0) == .orderReceived }
        case .preparing:
            return pending.filter {
                let s = simStore.stage(for: $0)
                return s == .preparingInKitchen || s == .safetyCheckedAndPacked
            }
        case .ready:
            return pending.filter { simStore.stage(for: $0) == .readyAtCounter }
        }
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Minimalist KDS Header Summary Bar
                    kdsSummaryHeader

                    // Live Incoming Order Audio/Haptic Alert Banner
                    if let incoming = workspaceVM.latestIncomingOrderAlert {
                        incomingNewOrderAlertBanner(incoming)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    // Filter Pills (`ทั้งหมด` / `เข้าใหม่` / `กำลังเตรียม` / `พร้อมรับ`)
                    kdsFilterStrip

                    // Peak-Hour Batch Advancement Control Card (1-Tap Stage Sweeps + Custom Multi-Select)
                    if totalAdvanceableCount > 0 {
                        peakHourBatchControlCard
                    }

                    // Active Verification Outcome Banner
                    if let result = workspaceVM.lastVerificationResult {
                        handoverFeedbackBanner(result)
                    }

                    // Live KDS Order Ticket List
                    if filteredOrders.isEmpty {
                        FoodLoopStateView(
                            icon: selectedFilter == .all ? "checkmark.circle" : "tray",
                            title: selectedFilter == .all
                                ? FL.t("ไม่มีออเดอร์ค้างในครัว", "Kitchen Queue Clear")
                                : FL.t("ไม่มีออเดอร์ในสถานะ \"\(selectedFilter.localizedTitle)\"", "No \"\(selectedFilter.localizedTitle)\" Orders"),
                            message: selectedFilter == .all
                                ? FL.t("ออเดอร์ใหม่จากผู้รับอาหารจะปรากฏบนหน้าจอครัวทันทีแบบเรียลไทม์", "New diner reservations appear on the kitchen board in real time.")
                                : FL.t("แตะ \"ทั้งหมด\" เพื่อดูคิวออเดอร์ที่กำลังเตรียมทั้งหมด", "Tap \"All\" to view all active kitchen tickets.")
                        )
                        .padding(.top, 12)
                    } else {
                        LazyVStack(spacing: 12) {
                            ForEach(filteredOrders) { res in
                                kdsOrderTicketCard(res)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, isBatchSelectionMode && !selectedOrderIds.isEmpty ? 156 : 96)
            }
            .background(FoodLoopColors.canvas)
            .refreshable {
                guard let ownerUid = session.currentUser?.id, !activeProviderId.isEmpty else { return }
                FoodLoopHaptics.lightTap()
                await workspaceVM.refreshWorkspace(ownerUid: ownerUid, providerId: activeProviderId)
            }

            VStack(spacing: 10) {
                if let toastText {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption.bold())
                        Text(toastText)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                        if toastAllowsUndo && workspaceVM.lastBatchSnapshot != nil {
                            Button {
                                FoodLoopHaptics.lightTap()
                                let reverted = workspaceVM.undoLastBatchAdvancement(simStore: simStore)
                                if reverted > 0 {
                                    showToast(
                                        FL.t("ย้อนกลับสถานะ \(reverted) ออเดอร์แล้ว", "Reverted \(reverted) order\(reverted == 1 ? "" : "s")"),
                                        allowsUndo: false
                                    )
                                }
                            } label: {
                                Text(FL.t("เลิกทำ", "Undo"))
                                    .font(.caption2.weight(.heavy))
                                    .foregroundStyle(Color(hex: 0x0B3D22))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(Color.white)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 10)
                    .background(FoodLoopColors.forest)
                    .clipShape(Capsule())
                    .shadow(color: Color.black.opacity(0.18), radius: 10, y: 4)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                // Floating Multi-Select Batch Advancement Dock
                if isBatchSelectionMode && !selectedOrderIds.isEmpty {
                    batchSelectionActionDock
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
        }
        .navigationTitle(FL.t("คิวครัวสด", "Live Kitchen Queue"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--preview-kds-batch-select") && !isBatchSelectionMode {
                let ids = Set(batchEligibleFilteredOrders.prefix(3).map(\.id))
                if !ids.isEmpty {
                    isBatchSelectionMode = true
                    selectedOrderIds = ids
                }
            }
            #endif
        }
        .sheet(item: $simulationTarget) { res in
            let matchedListing = workspaceVM.listings.first(where: { $0.id == res.listingId })
            FoodHandoverSimulationSheet(
                reservation: res,
                rawPickupToken: nil,
                storageMethod: matchedListing?.storageMethod ?? .chilledBelow5C,
                perspective: .merchant,
                listing: matchedListing,
                listingRepository: session.dependencies.listingRepository,
                onCommitRealHandover: {
                    await workspaceVM.verifyManualReference(res.referenceCode, providerId: activeProviderId)
                    return workspaceVM.lastVerificationResult
                }
            )
        }
        .alert(
            FL.t("ยืนยันลูกค้าไม่มารับ & เปิดรับสิทธิ์ใหม่?", "Mark No-Show & Relist Stock?"),
            isPresented: Binding(
                get: { noShowConfirmTarget != nil },
                set: { if !$0 { noShowConfirmTarget = nil } }
            )
        ) {
            Button(FL.t("ยกเลิก", "Cancel"), role: .cancel) { noShowConfirmTarget = nil }
            Button(FL.t("เปิดรับสิทธิ์ใหม่", "Relist Now"), role: .destructive) {
                if let target = noShowConfirmTarget {
                    noShowConfirmTarget = nil
                    Task {
                        if await workspaceVM.markNoShowAndRelist(target, providerId: activeProviderId, simStore: simStore) != nil {
                            FoodLoopHaptics.successBurst()
                            showToast(
                                FL.t("คืนสิทธิ์ \(target.referenceCode) กลับสู่หน้าร้านแล้ว", "Relisted \(target.referenceCode) back to store")
                            )
                        }
                    }
                }
            }
        } message: {
            if let target = noShowConfirmTarget {
                Text(
                    FL.t(
                        "รายการ \(target.referenceCode) (\(target.listingTitle)) จะถูกปิดเป็นไม่มารับและคืนจำนวนกลับหน้าร้านทันที เพื่อให้คนใกล้ร้านหรือผู้รอแจ้งเตือนจองรับแทน",
                        "Order \(target.referenceCode) will be marked No-Show and returned to live stock immediately so waitlisted neighbors can rescue it."
                    )
                )
            }
        }
    }

    // MARK: KDS Botanical Kitchen Command Header

    private var kdsSummaryHeader: some View {
        let activeTotal = workspaceVM.pendingReservations.count
        let doneTotal = workspaceVM.completedReservations.count
        let shiftTotal = max(1, activeTotal + doneTotal)
        let completionRatio = min(1.0, CGFloat(doneTotal) / CGFloat(shiftTotal))

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    PulsingLiveDot(color: Color(hex: 0x7CFF9E), size: 7)
                        .frame(width: 12)
                    Text(FL.t("ศูนย์ควบคุมคิวครัวสด (Live KDS)", "Live Kitchen Command (KDS)"))
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(.white)
                }
                Spacer()

                // 1-Tap Kitchen Bell Audio Chime Toggle
                Button {
                    FoodLoopHaptics.selectionTick()
                    workspaceVM.kdsAlertManager.isSoundEnabled.toggle()
                    if workspaceVM.kdsAlertManager.isSoundEnabled {
                        workspaceVM.kdsAlertManager.triggerAlertCue()
                        showToast(FL.t("เปิดเสียงแจ้งเตือนออเดอร์ใหม่แล้ว", "New-order chime enabled"))
                    } else {
                        showToast(FL.t("ปิดเสียงกระดิ่งครัวชั่วคราว (ยังสั่นเตือน)", "Kitchen chime muted (haptics active)"))
                    }
                } label: {
                    Image(systemName: workspaceVM.kdsAlertManager.isSoundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(workspaceVM.kdsAlertManager.isSoundEnabled ? Color(hex: 0x0B3D22) : Color.white.opacity(0.9))
                        .frame(width: 28, height: 28)
                        .background(workspaceVM.kdsAlertManager.isSoundEnabled ? Color(hex: 0x7CFF9E) : Color.white.opacity(0.18))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    workspaceVM.kdsAlertManager.isSoundEnabled
                        ? FL.t("ปิดเสียงแจ้งเตือนออเดอร์เข้าครัว", "Mute kitchen new-order chime")
                        : FL.t("เปิดเสียงแจ้งเตือนออเดอร์เข้าครัว", "Enable kitchen new-order chime")
                )

                Text(FL.t("ส่งมอบแล้ว \(Int((completionRatio * 100).rounded()))%", "\(Int((completionRatio * 100).rounded()))% Handed Over"))
                    .font(.caption2.weight(.heavy).monospacedDigit())
                    .foregroundStyle(FoodLoopColors.forestDeep)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
                    .background(Color(hex: 0xFFE57A))
                    .clipShape(Capsule())
            }

            HStack(spacing: 8) {
                kdsGlassPod(
                    count: stageCounts.incoming,
                    label: FL.t("เข้าใหม่", "Incoming"),
                    valueColor: Color(hex: 0xFFE57A)
                )
                kdsGlassPod(
                    count: stageCounts.preparing,
                    label: FL.t("กำลังเตรียม", "Preparing"),
                    valueColor: Color(hex: 0x7DD3FC)
                )
                kdsGlassPod(
                    count: stageCounts.ready,
                    label: FL.t("พร้อมรับ", "Ready"),
                    valueColor: Color(hex: 0x7CFF9E)
                )
                kdsGlassPod(
                    count: doneTotal,
                    label: FL.t("ส่งมอบแล้ว", "Done"),
                    valueColor: .white
                )
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.16))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [Color(hex: 0x7CFF9E), Color(hex: 0xFFE57A)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(12, geo.size.width * completionRatio))
                }
            }
            .frame(height: 6)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            FoodLoopColors.emeraldSignatureGradient
                .overlay(alignment: .topTrailing) {
                    Circle()
                        .fill(FoodLoopColors.marigold.opacity(0.28))
                        .frame(width: 170, height: 170)
                        .blur(radius: 34)
                        .offset(x: 42, y: -52)
                }
                .clipped()
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: FoodLoopColors.forestDeep.opacity(0.22), radius: 14, y: 6)
    }

    private func incomingNewOrderAlertBanner(_ res: Reservation) -> some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.22))
                    .frame(width: 34, height: 34)
                Image(systemName: "bell.and.waves.left.and.right.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color(hex: 0xFFE57A))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(FL.t("ออเดอร์ใหม่เข้าครัว! · \(res.referenceCode)", "New Kitchen Order! · \(res.referenceCode)"))
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.white)
                Text(FL.t("\(res.listingTitle) ×\(res.quantity) ชุด", "\(FL.listingTitle(res.listingTitle)) ×\(res.quantity)"))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.white.opacity(0.9))
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Button {
                FoodLoopHaptics.lightTap()
                withAnimation(FoodLoopSpring.snappy) {
                    selectedFilter = .incoming
                    workspaceVM.dismissIncomingOrderAlert()
                }
            } label: {
                Text(FL.t("รับทราบ", "Got it"))
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(Color(hex: 0x0B3D22))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color(hex: 0xFFE57A))
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
        .background(
            LinearGradient(
                colors: [Color(hex: 0xC64D0B), FoodLoopColors.coralFlash],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: FoodLoopColors.coralFlash.opacity(0.28), radius: 10, y: 4)
    }

    private func kdsGlassPod(count: Int, label: String, valueColor: Color) -> some View {
        VStack(spacing: 3) {
            Text("\(count)")
                .font(.title3.weight(.heavy).monospacedDigit())
                .foregroundStyle(valueColor)
                .contentTransition(.numericText())
            Text(label)
                .flScaledFont(size: 10, weight: .bold)
                .foregroundStyle(Color.white.opacity(0.84))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .background(Color.white.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label): \(count)")
    }

    // MARK: Filter Strip

    private var kdsFilterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(KDSFilter.allCases) { tab in
                    let isSelected = selectedFilter == tab
                    let count: Int = {
                        switch tab {
                        case .all: return workspaceVM.pendingReservations.count
                        case .incoming: return stageCounts.incoming
                        case .preparing: return stageCounts.preparing
                        case .ready: return stageCounts.ready
                        }
                    }()

                    Button {
                        FoodLoopHaptics.selectionTick()
                        withAnimation(FoodLoopSpring.snappy) {
                            selectedFilter = tab
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text(tab.localizedTitle)
                                .font(.caption.weight(.semibold))
                            Text("\(count)")
                                .font(.caption2.weight(.bold).monospacedDigit())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(isSelected ? Color.white.opacity(0.20) : FoodLoopColors.canvas)
                                .clipShape(Capsule())
                        }
                        .foregroundStyle(isSelected ? .white : FoodLoopColors.inkPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(isSelected ? FoodLoopColors.forestSolid : FoodLoopColors.surface)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(isSelected ? Color.clear : FoodLoopColors.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: Peak-Hour Batch Advancement Control Card (1-Tap Stage Sweeps + Custom Multi-Select)

    private var peakHourBatchControlCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(FoodLoopColors.mint)
                        .frame(width: 30, height: 30)
                    Image(systemName: "bolt.fill")
                        .font(.caption.bold())
                        .foregroundStyle(FoodLoopColors.forest)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(FL.t("อัปเดตหลายออเดอร์พร้อมกัน (ช่วงเร่งด่วน)", "Peak-Hour Batch Advancement"))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text(
                        isBatchSelectionMode
                            ? FL.t("แตะเลือกออเดอร์ที่ต้องการอัปเดตพร้อมกันด้านล่าง", "Tap tickets below to update multiple orders at once")
                            : FL.t("เลื่อนสถานะยกชุดใน 1 แตะ หรือเลือกเองหลายรายการ", "Sweep a stage in 1 tap or multi-select specific tickets")
                    )
                    .font(.caption2)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                Button {
                    FoodLoopHaptics.selectionTick()
                    withAnimation(FoodLoopSpring.snappy) {
                        isBatchSelectionMode.toggle()
                        if !isBatchSelectionMode {
                            selectedOrderIds.removeAll()
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: isBatchSelectionMode ? "checkmark.circle.fill" : "checklist")
                            .flScaledFont(size: 10.5, weight: .bold)
                        Text(isBatchSelectionMode ? FL.t("เสร็จสิ้น", "Done") : FL.t("เลือกเอง", "Select"))
                            .font(.caption2.weight(.bold))
                    }
                    .foregroundStyle(isBatchSelectionMode ? .white : FoodLoopColors.forest)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6.5)
                    .background(isBatchSelectionMode ? FoodLoopColors.forest : FoodLoopColors.mint)
                    .clipShape(Capsule())
                    .fixedSize()
                }
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.95, enableHaptic: false))
            }

            if isBatchSelectionMode {
                let allEligibleIds = Set(batchEligibleFilteredOrders.map(\.id))
                let isAllSelected = !allEligibleIds.isEmpty && allEligibleIds.isSubset(of: selectedOrderIds)

                HStack(spacing: 8) {
                    Button {
                        FoodLoopHaptics.selectionTick()
                        withAnimation(FoodLoopSpring.snappy) {
                            if isAllSelected {
                                selectedOrderIds.subtract(allEligibleIds)
                            } else {
                                selectedOrderIds.formUnion(allEligibleIds)
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: isAllSelected ? "checkmark.square.fill" : "square")
                                .font(.caption.bold())
                            Text(
                                isAllSelected
                                    ? FL.t("ยกเลิกเลือกทั้งหมด", "Deselect All")
                                    : FL.t("เลือกทั้งหมดในหน้านี้ (\(allEligibleIds.count))", "Select All (\(allEligibleIds.count))")
                            )
                            .font(.caption2.weight(.bold))
                        }
                        .foregroundStyle(FoodLoopColors.forest)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(FoodLoopColors.surface)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(FoodLoopColors.forest.opacity(0.25), lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Text(FL.t("เลือกแล้ว \(selectedOrderIds.count) รายการ", "\(selectedOrderIds.count) selected"))
                        .font(.caption2.weight(.heavy).monospacedDigit())
                        .foregroundStyle(selectedOrderIds.isEmpty ? FoodLoopColors.inkSecondary : FoodLoopColors.forest)
                }
            } else {
                // 1-Tap Stage-Lane Sweep Pills (only showing active non-zero stages)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if detailedCounts.incoming > 0 {
                            quickBatchPill(
                                icon: "bell.badge.fill",
                                label: FL.t("รับเข้าครัวทั้งหมด (\(detailedCounts.incoming))", "Accept New (\(detailedCounts.incoming))"),
                                tint: FoodLoopColors.accentDeep,
                                bg: FoodLoopColors.cream
                            ) {
                                await runStageSweep(
                                    from: .orderReceived,
                                    to: .preparingInKitchen,
                                    thLabel: "รับเข้าครัวพร้อมกัน",
                                    enLabel: "Accepted into kitchen"
                                )
                            }
                        }

                        if detailedCounts.preparing > 0 {
                            quickBatchPill(
                                icon: "checkmark.shield.fill",
                                label: FL.t("ตรวจ & แพ็กทั้งหมด (\(detailedCounts.preparing))", "Seal Prep (\(detailedCounts.preparing))"),
                                tint: Color.adaptive(lightHex: 0x165E8A, darkHex: 0x7DD3FC),
                                bg: Color.adaptive(lightHex: 0xEDF4FA, darkHex: 0x152B3F)
                            ) {
                                await runStageSweep(
                                    from: .preparingInKitchen,
                                    to: .safetyCheckedAndPacked,
                                    thLabel: "ตรวจคุณภาพและแพ็กพร้อมกัน",
                                    enLabel: "Marked sealed & packed"
                                )
                            }
                        }

                        if detailedCounts.safetyChecked > 0 {
                            quickBatchPill(
                                icon: "bag.fill.badge.plus",
                                label: FL.t("พร้อมรับทั้งหมด (\(detailedCounts.safetyChecked))", "Ready All (\(detailedCounts.safetyChecked))"),
                                tint: .white,
                                bg: FoodLoopColors.forest
                            ) {
                                await runStageSweep(
                                    from: .safetyCheckedAndPacked,
                                    to: .readyAtCounter,
                                    thLabel: "พร้อมรับหน้าร้านและแจ้งลูกค้าแล้ว",
                                    enLabel: "Marked ready & notified diners"
                                )
                            }
                        }
                    }
                }
            }
        }
        .padding(13)
        .background(FoodLoopColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(isBatchSelectionMode ? FoodLoopColors.forest.opacity(0.35) : FoodLoopColors.border.opacity(0.9), lineWidth: 1)
        )
        .shadow(color: FoodLoopColors.forest.opacity(0.05), radius: 8, y: 3)
    }

    private func quickBatchPill(
        icon: String,
        label: String,
        tint: Color,
        bg: Color,
        action: @escaping () async -> Void
    ) -> some View {
        Button {
            FoodLoopHaptics.mediumTap()
            Task { await action() }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .flScaledFont(size: 10.5, weight: .bold)
                Text(label)
                    .font(.caption2.weight(.bold))
                    .lineLimit(1)
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 11)
            .padding(.vertical, 7.5)
            .background(bg)
            .clipShape(Capsule())
        }
        .disabled(isRunningBatchUpdate)
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.95, enableHaptic: false))
    }

    private var batchSelectionActionDock: some View {
        let count = selectedOrderIds.count
        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    FoodLoopHaptics.mediumTap()
                    Task { await runSelectedBatchAdvance(targetStage: nil) }
                } label: {
                    HStack(spacing: 6) {
                        if isRunningBatchUpdate {
                            ProgressView().tint(.white).controlSize(.mini)
                        } else {
                            Image(systemName: "forward.fill")
                                .font(.caption2.bold())
                        }
                        Text(FL.t("เลื่อนขั้นพร้อมกัน (\(count))", "Advance \(count) → Next"))
                            .font(.caption.weight(.heavy))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(FoodLoopColors.forest)
                    .clipShape(Capsule())
                }
                .disabled(isRunningBatchUpdate)
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))

                Button {
                    FoodLoopHaptics.mediumTap()
                    Task { await runSelectedBatchAdvance(targetStage: .readyAtCounter) }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "bell.badge.fill")
                            .font(.caption2.bold())
                        Text(FL.t("พร้อมรับทันที", "All Ready"))
                            .font(.caption.weight(.bold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(FoodLoopColors.forest)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(FoodLoopColors.mint)
                    .clipShape(Capsule())
                }
                .disabled(isRunningBatchUpdate)
                .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))

                Button {
                    FoodLoopHaptics.lightTap()
                    withAnimation(FoodLoopSpring.snappy) {
                        selectedOrderIds.removeAll()
                        isBatchSelectionMode = false
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.bold())
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                        .frame(width: 38, height: 38)
                        .background(FoodLoopColors.canvas)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(FL.t("ยกเลิกการเลือก", "Clear selection"))
            }
        }
        .padding(12)
        .background(FoodLoopColors.surface.opacity(0.98))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(FoodLoopColors.forest.opacity(0.24), lineWidth: 1)
        )
        .shadow(color: FoodLoopColors.forest.opacity(0.18), radius: 16, y: 6)
    }

    private func runStageSweep(
        from sourceStage: FoodPreparationStage,
        to targetStage: FoodPreparationStage,
        thLabel: String,
        enLabel: String
    ) async {
        isRunningBatchUpdate = true
        defer { isRunningBatchUpdate = false }
        let outcome = await workspaceVM.batchAdvanceStageGroup(
            from: sourceStage,
            to: targetStage,
            simStore: simStore
        )
        if outcome.updatedCount > 0 {
            FoodLoopHaptics.successBurst()
            showToast(
                FL.t("\(thLabel) \(outcome.updatedCount) รายการ", "\(enLabel) (\(outcome.updatedCount))"),
                allowsUndo: true
            )
        }
    }

    private func runSelectedBatchAdvance(targetStage: FoodPreparationStage?) async {
        isRunningBatchUpdate = true
        defer { isRunningBatchUpdate = false }
        let ids = selectedOrderIds
        let outcome = await workspaceVM.batchAdvanceKDSOrders(
            reservationIds: ids,
            targetStage: targetStage,
            simStore: simStore
        )
        withAnimation(FoodLoopSpring.snappy) {
            selectedOrderIds.removeAll()
            isBatchSelectionMode = false
        }
        if outcome.updatedCount > 0 {
            FoodLoopHaptics.successBurst()
            if outcome.notifiedReadyCount > 0 {
                showToast(
                    FL.t(
                        "อัปเดตพร้อมรับ \(outcome.updatedCount) รายการ · แจ้งลูกค้าแล้ว",
                        "Marked \(outcome.updatedCount) ready · Diners notified"
                    ),
                    allowsUndo: true
                )
            } else {
                showToast(
                    FL.t(
                        "อัปเดตสถานะพร้อมกัน \(outcome.updatedCount) รายการแล้ว",
                        "Advanced \(outcome.updatedCount) order\(outcome.updatedCount == 1 ? "" : "s") together"
                    ),
                    allowsUndo: true
                )
            }
        }
    }

    // MARK: Individual KDS Order Ticket Card

    private func kdsOrderTicketCard(_ res: Reservation) -> some View {
        let stage = simStore.stage(for: res)
        let matchedListing = workspaceVM.listings.first(where: { $0.id == res.listingId })
        let minutesLeft = max(0, Int(res.pickupEndAt.timeIntervalSinceNow / 60))
        let isUrgent = minutesLeft <= 20
        let paidTx = paymentManager.transaction(forReservationId: res.id)
        let safetyCheck = simStore.safetyCheck(for: res.id)
        let isEligibleForBatch = stage.rawValue < FoodPreparationStage.readyAtCounter.rawValue
        let isSelectedForBatch = selectedOrderIds.contains(res.id)

        return VStack(alignment: .leading, spacing: 12) {
            // Ticket Top Row: Selection Checkbox (in Batch Mode) + Order # + Countdown + Payment Tag
            HStack(spacing: 8) {
                if isBatchSelectionMode && isEligibleForBatch {
                    Image(systemName: isSelectedForBatch ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isSelectedForBatch ? FoodLoopColors.forest : FoodLoopColors.mutedInk)
                }

                Text(res.referenceCode)
                    .font(.caption.weight(.bold).monospaced())
                    .foregroundStyle(FoodLoopColors.forest)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(FoodLoopColors.mint)
                    .clipShape(Capsule())

                HStack(spacing: 4) {
                    Image(systemName: "clock")
                        .flScaledFont(size: 10, weight: .semibold)
                    Text(FL.t("รับถึง \(BangkokDateFormatter.timeString(res.pickupEndAt)) น.", "Until \(FL.timeString(res.pickupEndAt))"))
                        .font(.caption2.weight(.semibold))
                }
                .foregroundStyle(isUrgent ? FoodLoopColors.danger : FoodLoopColors.inkSecondary)

                Spacer()

                if let paidTx, paidTx.status == .paid {
                    Text(FL.t("พร้อมเพย์ ✓", "PromptPay ✓"))
                        .flScaledFont(size: 10, weight: .bold)
                        .foregroundStyle(Color.adaptive(lightHex: 0x16427A, darkHex: 0x7CC5FF))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(Color.adaptive(lightHex: 0xEEF4FB, darkHex: 0x16293D))
                        .clipShape(Capsule())
                } else {
                    Text(res.priceMode == .free ? FL.t("แจกฟรี", "Free") : THBFormatter.format(satang: res.amountDueSatang))
                        .flScaledFont(size: 10, weight: .bold)
                        .foregroundStyle(res.priceMode == .free ? FoodLoopColors.forest : FoodLoopColors.accentDeep)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(res.priceMode == .free ? FoodLoopColors.mint.opacity(0.65) : FoodLoopColors.cream)
                        .clipShape(Capsule())
                }
            }

            // Live Diner Arrival / Running-Late Ping Banner (helps staff prioritize counter handover & prevent false No-Shows)
            if let arrival = res.dinerArrivalStatus {
                HStack(spacing: 7) {
                    Image(systemName: arrival.systemImage)
                        .flScaledFont(size: 11.5, weight: .bold)
                    Text(arrival.merchantBannerTitle)
                        .flSingleLineMeta(size: 11.5, weight: .bold, minScale: 0.78)
                    Spacer(minLength: 4)
                }
                .foregroundStyle(
                    arrival.isRunningLate
                        ? FoodLoopColors.accentDeep
                        : (arrival == .arrivedAtCounter ? FoodLoopColors.forest : Color.adaptive(lightHex: 0x113566, darkHex: 0x7CC5FF))
                )
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(
                    arrival.isRunningLate
                        ? FoodLoopColors.cream
                        : (arrival == .arrivedAtCounter ? FoodLoopColors.mint : Color.adaptive(lightHex: 0xEBF3FC, darkHex: 0x16293D))
                )
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            }

            // Dish Photo + Title + Quantity + Kitchen SOP Food-Safety Chips
            HStack(alignment: .center, spacing: 12) {
                FoodListingImageView(
                    category: matchedListing?.category ?? .cookedMeal,
                    imagePath: matchedListing?.primaryImagePath,
                    height: 58
                )
                .frame(width: 58, height: 58)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(FL.listingTitle(res.listingTitle))
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(FL.t("×\(res.quantity) ชุด", "×\(res.quantity)"))
                            .font(.subheadline.weight(.heavy).monospacedDigit())
                            .foregroundStyle(FoodLoopColors.forest)
                    }

                    // Storage + Allergen Sticker Reminder for Kitchen Packing
                    HStack(spacing: 6) {
                        if let listing = matchedListing {
                            Label(FL.storageMethod(listing.storageMethod), systemImage: listing.storageMethod.systemImage)
                                .flScaledFont(size: 10.5, weight: .medium)
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                                .lineLimit(1)
                        } else {
                            Text(FL.isEnglish ? "Show QR code at pickup counter" : res.pickupInstructions)
                                .flScaledFont(size: 10.5)
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                                .lineLimit(1)
                        }
                    }

                    HStack(spacing: 5) {
                        if engagement.isBYOC(reservationId: res.id) {
                            HStack(spacing: 3) {
                                Image(systemName: "arrow.3.trianglepath")
                                    .flScaledFont(size: 9, weight: .bold)
                                Text(FL.t("BYOC · นำกล่องมาเอง", "BYOC · Own Box"))
                                    .flScaledFont(size: 9.5, weight: .heavy)
                                    .lineLimit(1)
                            }
                            .foregroundStyle(FoodLoopColors.forest)
                            .padding(.horizontal, 7.5)
                            .padding(.vertical, 3)
                            .background(Color(hex: 0xE6F7EC))
                            .clipShape(Capsule())
                        }

                        if let safetyCheck, safetyCheck.overallPassed {
                            HStack(spacing: 4) {
                                Image(systemName: "checkmark.seal.fill")
                                    .flScaledFont(size: 9.5, weight: .bold)
                                Text(safetyCheck.compactAuditBadgeText)
                                    .flScaledFont(size: 10, weight: .bold)
                                    .lineLimit(1)
                            }
                            .foregroundStyle(FoodLoopColors.forest)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(FoodLoopColors.mint.opacity(0.85))
                            .clipShape(Capsule())
                        } else if let listing = matchedListing {
                            let localizedAllergens = listing.allergenDisclosure.map(FL.allergen).joined(separator: ", ")
                            let allergenLabel = listing.allergenUnknown
                                ? FL.t("ติดป้าย: โปรดสอบถามสารก่อภูมิแพ้", "Label: Ask staff about allergens")
                                : (listing.allergenDisclosure.isEmpty
                                    ? FL.t("ตรวจสอบฉลากก่อนปิดผนึก", "Verify allergen label before sealing")
                                    : FL.t("ติดฉลากภูมิแพ้: \(localizedAllergens)", "Allergen label: \(localizedAllergens)"))
                            Text(allergenLabel)
                                .flScaledFont(size: 10, weight: .semibold)
                                .foregroundStyle(listing.allergenUnknown ? FoodLoopColors.accentDeep : FoodLoopColors.forest)
                                .lineLimit(1)
                        }
                    }
                }
            }

            // Minimalist 4-Step Kitchen Progress Bar
            kdsFourStepProgress(currentStage: stage)

            // Primary 1-Tap Kitchen Action Row (hidden when selecting tickets in batch mode for zero mis-taps)
            if !isBatchSelectionMode {
                HStack(spacing: 8) {
                    if stage.rawValue < FoodPreparationStage.readyAtCounter.rawValue {
                        Button {
                            FoodLoopHaptics.mediumTap()
                            Task {
                                let next = await workspaceVM.advanceKDSStage(for: res, simStore: simStore)
                                if next == .readyAtCounter {
                                    showToast(FL.t(
                                        "\(res.referenceCode) พร้อมรับแล้ว · แจ้งเตือนลูกค้าเรียบร้อย",
                                        "\(res.referenceCode) Ready · Diner notified"
                                    ))
                                } else {
                                    showToast(FL.t(
                                        "อัปเดต \(res.referenceCode) → \(FL.prepStageBadge(next))",
                                        "Updated \(res.referenceCode) → \(FL.prepStageBadge(next))"
                                    ))
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: stage == .safetyCheckedAndPacked ? "bell.badge.fill" : "arrow.forward.circle.fill")
                                    .font(.caption.weight(.semibold))
                                Text(FL.prepStageAction(stage))
                                    .font(.caption.weight(.bold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(stage == .safetyCheckedAndPacked ? FoodLoopColors.leaf : FoodLoopColors.forest)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
                        .accessibilityLabel("\(FL.prepStageAction(stage)) \(res.referenceCode)")
                        .accessibilityHint(FL.t("แตะเพื่อเลื่อนสถานะออร์เดอร์ไปยังขั้นถัดไป", "Double tap to advance this kitchen order to the next stage"))

                        // 1-Tap Vision OCR Temp & Seal Scan button during Steps 2–3
                        if stage == .preparingInKitchen || stage == .safetyCheckedAndPacked {
                            Button {
                                FoodLoopHaptics.mediumTap()
                                Task {
                                    await runQuickVisionSafetyCheck(
                                        for: res,
                                        storageMethod: matchedListing?.storageMethod ?? .hotAbove63C
                                    )
                                }
                            } label: {
                                Group {
                                    if scanningSafetyOrderId == res.id {
                                        ProgressView()
                                            .scaleEffect(0.75)
                                            .tint(FoodLoopColors.forest)
                                    } else {
                                        Image(systemName: safetyCheck?.overallPassed == true ? "checkmark.seal.fill" : "camera.viewfinder")
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(safetyCheck?.overallPassed == true ? FoodLoopColors.forest : Color(hex: 0x0277BD))
                                    }
                                }
                                .frame(width: 38, height: 38)
                                .background(safetyCheck?.overallPassed == true ? FoodLoopColors.mint : Color(hex: 0xEBF6FC))
                                .clipShape(Circle())
                            }
                            .disabled(scanningSafetyOrderId == res.id)
                            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
                            .accessibilityLabel(FL.t("สแกนอุณหภูมิและซีลด้วย Vision OCR", "1-tap Vision OCR temp and seal check"))
                        }
                    } else {
                        Button {
                            FoodLoopHaptics.mediumTap()
                            if let onOpenScanner, !session.dependencies.isUsingLocalPilotEngine {
                                onOpenScanner()
                            } else {
                                Task {
                                    confirmingHandoverId = res.id
                                    defer { confirmingHandoverId = nil }
                                    await workspaceVM.verifyManualReference(res.referenceCode, providerId: activeProviderId)
                                    if workspaceVM.lastVerificationResult?.outcome == .valid {
                                        FoodLoopHaptics.successBurst()
                                        showToast(FL.t(
                                            "ส่งมอบ \(res.referenceCode) สำเร็จแล้ว",
                                            "Handed over \(res.referenceCode)"
                                        ))
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                if confirmingHandoverId == res.id {
                                    ProgressView().tint(.white).controlSize(.mini)
                                } else {
                                    Image(systemName: "qrcode.viewfinder")
                                        .font(.caption.weight(.semibold))
                                }
                                Text(FL.t("สแกน QR ส่งมอบอาหาร", "Scan QR to Hand Over"))
                                    .font(.caption.weight(.bold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(FoodLoopColors.forest)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
                        .accessibilityLabel(FL.t("สแกน QR ส่งมอบ \(res.referenceCode)", "Scan QR handover for \(res.referenceCode)"))
                        .accessibilityHint(FL.t("แตะเพื่อเปิดกล้องสแกนส่งมอบอาหาร", "Double tap to open the pickup QR scanner"))
                    }

                    Menu {
                        Button {
                            simulationTarget = res
                        } label: {
                            Label(FL.t("เปิดรายละเอียด & Vision OCR", "Order Details & Vision OCR"), systemImage: "camera.viewfinder")
                        }

                        Section(FL.t("ส่งข้อความด่วนให้ลูกค้า (Zero-PII)", "Quick Diner Update (Zero-PII)")) {
                            ForEach(MerchantQuickPreset.allCases) { preset in
                                Button {
                                    FoodLoopHaptics.lightTap()
                                    _ = engagement.sendPresetUpdate(forReservationId: res.id, preset: preset)
                                    showToast(FL.t("ส่งข้อความ \"\(preset.shortMenuLabel)\" แล้ว", "Sent \"\(preset.shortMenuLabel)\""))
                                } label: {
                                    Label(preset.shortMenuLabel, systemImage: preset.systemImage)
                                }
                            }
                        }

                        Section {
                            Button(role: .destructive) {
                                FoodLoopHaptics.warningBuzz()
                                noShowConfirmTarget = res
                            } label: {
                                Label(FL.t("ไม่มารับ · ปล่อยสิทธิ์คืนหน้าร้าน", "Mark No-Show & Relist"), systemImage: "arrow.uturn.backward.circle")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(FoodLoopColors.forest)
                            .frame(width: 38, height: 38)
                            .background(FoodLoopColors.mint.opacity(0.75))
                            .clipShape(Circle())
                    }
                    .accessibilityLabel(FL.t("ตัวเลือกเพิ่มเติม (ข้อความด่วน / ไม่มารับ)", "More actions (Presets / No-Show)"))
                }
            }
        }
        .padding(14)
        .foodLoopCard()
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(isSelectedForBatch ? FoodLoopColors.forest : Color.clear, lineWidth: 2)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            guard isBatchSelectionMode && isEligibleForBatch else { return }
            FoodLoopHaptics.selectionTick()
            withAnimation(FoodLoopSpring.snappy) {
                if selectedOrderIds.contains(res.id) {
                    selectedOrderIds.remove(res.id)
                } else {
                    selectedOrderIds.insert(res.id)
                }
            }
        }
    }

    private func runQuickVisionSafetyCheck(for res: Reservation, storageMethod: StorageMethod) async {
        scanningSafetyOrderId = res.id
        defer { scanningSafetyOrderId = nil }
        let sample = SmartFoodSafetyVisionScanner.makeThermometerAndSealLabelImage(
            storageMethod: storageMethod,
            referenceCode: res.referenceCode
        )
        let result = await SmartFoodSafetyVisionScanner.analyze(
            image: sample,
            storageMethod: storageMethod
        )
        simStore.recordSafetyCheck(result, for: res.id, advanceToSafetyStageIfEarlier: true)
        if result.overallPassed {
            FoodLoopHaptics.successBurst()
            showToast(result.compactAuditBadgeText, allowsUndo: false)
        } else {
            FoodLoopHaptics.warningBuzz()
            showToast(result.localizedHeadline, allowsUndo: false)
        }
    }

    private func kdsFourStepProgress(currentStage: FoodPreparationStage) -> some View {
        let steps: [(FoodPreparationStage, String)] = [
            (.orderReceived, FL.t("เข้าใหม่", "New")),
            (.preparingInKitchen, FL.t("เตรียม", "Prep")),
            (.safetyCheckedAndPacked, FL.t("ตรวจผนึก", "Sealed")),
            (.readyAtCounter, FL.t("พร้อมรับ", "Ready"))
        ]

        return HStack(spacing: 4) {
            ForEach(steps, id: \.0) { step, label in
                let isReached = currentStage.rawValue >= step.rawValue
                let isCurrent = currentStage == step
                VStack(spacing: 4) {
                    Capsule()
                        .fill(isReached ? FoodLoopColors.forest : FoodLoopColors.border.opacity(0.7))
                        .frame(height: 4)
                    Text(label)
                        .flScaledFont(size: 9.5, weight: isCurrent ? .bold : .medium)
                        .foregroundStyle(isCurrent ? FoodLoopColors.forest : (isReached ? FoodLoopColors.inkPrimary : FoodLoopColors.mutedInk))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func localizedVerificationMessage(_ result: PickupVerificationResult) -> String {
        guard FL.isEnglish else { return result.message }
        switch result.message {
        case "ยืนยันการรับอาหารสำเร็จ!":
            return "Pickup verified and completed!"
        case "ไม่พบข้อมูลการจองสำหรับ QR Code หรือรหัสนี้":
            return "No reservation found for this QR code or reference."
        case "QR Code นี้ไม่ใช่รายการจองของร้านคุณ":
            return "This QR code belongs to a different partner store."
        case "QR Code นี้ถูกใช้ยืนยันการรับอาหารแล้ว":
            return "This QR code has already been redeemed."
        case "รายการจองนี้ถูกยกเลิกแล้ว":
            return "This reservation has already been cancelled."
        case "หมดเวลารับอาหารสำหรับรายการจองนี้แล้ว":
            return "The pickup window for this reservation has expired."
        default:
            switch result.outcome {
            case .valid: return "Pickup verified and completed!"
            case .alreadyUsed: return "This QR code has already been redeemed."
            case .expired: return "The pickup window for this reservation has expired."
            case .invalid: return "Unable to verify this QR code or booking reference."
            }
        }
    }

    private func handoverFeedbackBanner(_ result: PickupVerificationResult) -> some View {
        HStack(spacing: 10) {
            Image(systemName: result.outcome == .valid ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(result.outcome == .valid ? FoodLoopColors.forest : FoodLoopColors.accentDeep)
            Text(localizedVerificationMessage(result))
                .font(.caption.weight(.semibold))
                .foregroundStyle(FoodLoopColors.inkPrimary)
            Spacer()
            Button {
                workspaceVM.clearLastVerification()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2.bold())
                    .foregroundStyle(FoodLoopColors.inkSecondary)
            }
        }
        .padding(12)
        .background(result.outcome == .valid ? FoodLoopColors.mint : FoodLoopColors.cream)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func showToast(_ text: String, allowsUndo: Bool = false) {
        withAnimation(FoodLoopSpring.snappy) {
            toastText = text
            toastAllowsUndo = allowsUndo
        }
        Task {
            try? await Task.sleep(for: .seconds(allowsUndo ? 4.5 : 2.2))
            withAnimation(FoodLoopSpring.snappy) {
                if toastText == text {
                    toastText = nil
                    toastAllowsUndo = false
                }
            }
        }
    }
}
