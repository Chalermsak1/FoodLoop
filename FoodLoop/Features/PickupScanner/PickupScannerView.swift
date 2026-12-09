import SwiftUI
import TipKit
import UIKit

/// 02 · Merchant Reservation Management & Realistic Counter QR Pickup Scanner.
/// Strictly displays all 4 mandatory outcomes: `Valid`, `Already Used`, `Expired`, `Invalid`,
/// prevents duplicate confirmation, supports hardware torch & VisionKit scanning on physical devices,
/// and provides a clean manual reference fallback for dead/cracked customer screens.
public struct PickupScannerView: View {
    public enum QueueSegment: String, CaseIterable {
        case pending = "รอรับ"
        case completed = "รับแล้ว"

        @MainActor
        var localizedTitle: String {
            switch self {
            case .pending: return FL.t("รอรับ", "Pending")
            case .completed: return FL.t("รับแล้ว", "Picked Up")
            }
        }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var segmentNamespace

    @Bindable var session: AppSessionViewModel
    @Bindable var workspaceVM: ProviderWorkspaceViewModel

    @State private var selectedSegment: QueueSegment = .pending
    @State private var manualCodeInput: String = ""
    @State private var showManualEntry: Bool = false
    @State private var isTorchOn: Bool = false
    @State private var isOpticalLocked: Bool = false
    @State private var scanLineY: CGFloat = -58
    @State private var simulationReservation: Reservation?
    @State private var simStore = FoodPreparationSimulationStore.shared
    @State private var paymentManager = PromptPayPaymentManager.shared

    public init(session: AppSessionViewModel, workspaceVM: ProviderWorkspaceViewModel) {
        self.session = session
        self.workspaceVM = workspaceVM
    }

    private var activeProviderId: String {
        session.myProvider?.id ?? ""
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Sliding Segmented Queue Filter (`รอรับ (N)` vs `รับแล้ว (M)`)
                HStack(spacing: 6) {
                    segmentButton(.pending, count: workspaceVM.pendingReservations.count)
                    segmentButton(.completed, count: workspaceVM.completedReservations.count)
                }
                .padding(4)
                .background(FoodLoopColors.surface)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(FoodLoopColors.border, lineWidth: 1))

                // Native TipKit Highlight for Atomic Single-Use Counter Handover
                TipView(MerchantKDSHandoverTip(language: FL.language))
                    .tipViewStyle(FoodLoopMinimalTipViewStyle())

                // Realistic POS Counter Camera QR Scanner + Collapsible Manual Fallback
                counterScannerStudio

                // Explicit 4-Outcome Verification Result Banner (Valid / Already Used / Expired / Invalid)
                if let result = workspaceVM.lastVerificationResult {
                    verificationResultCard(result)
                }

                // Queue List
                let queue = selectedSegment == .pending
                    ? workspaceVM.pendingReservations.sorted { $0.pickupEndAt < $1.pickupEndAt }
                    : workspaceVM.completedReservations

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(selectedSegment == .pending ? FL.t("คิวรอรับอาหาร", "Pickup Queue") : FL.t("ส่งมอบสำเร็จแล้ว", "Completed Handovers"))
                            .font(.headline)
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                        Spacer()
                        Text(FL.t("\(queue.count) รายการ", "\(queue.count) order(s)"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(FoodLoopColors.forest)
                    }

                    if queue.isEmpty {
                        FoodLoopStateView(
                            icon: selectedSegment == .pending ? "tray" : "checkmark.seal",
                            title: selectedSegment == .pending ? FL.t("ไม่มีคิวรอรับในขณะนี้", "No Pending Pickups") : FL.t("ยังไม่มีรายการที่ส่งมอบสำเร็จ", "No Completed Handovers Yet"),
                            message: FL.t("รายการจองจากผู้รับอาหารจะอัปเดตแบบเรียลไทม์ที่นี่", "New reservations from diners appear here in real time.")
                        )
                    } else {
                        LazyVStack(spacing: 12) {
                            ForEach(queue) { res in
                                reservationQueueCard(res)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 90)
        }
        .background(FoodLoopColors.canvas)
        .navigationTitle(FL.t("รายการจอง & สแกน QR", "Queue & QR Scanner"))
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            if isTorchOn {
                isTorchOn = false
                QRScannerCameraView.setTorch(enabled: false)
            }
        }
        .sheet(item: $simulationReservation) { res in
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
    }

    // MARK: - Segmented Filter

    private func segmentButton(_ seg: QueueSegment, count: Int) -> some View {
        let isSelected = selectedSegment == seg
        return Button {
            FoodLoopHaptics.selectionTick()
            withAnimation(FoodLoopSpring.snappy) {
                selectedSegment = seg
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: seg == .pending ? "clock" : "checkmark.seal.fill")
                    .font(.caption.weight(.semibold))
                Text(seg.localizedTitle)
                    .font(.subheadline.weight(.semibold))
                Text("\(count)")
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(isSelected ? Color.white.opacity(0.20) : FoodLoopColors.mint)
                    .foregroundStyle(isSelected ? .white : FoodLoopColors.forest)
                    .clipShape(Capsule())
            }
            .foregroundStyle(isSelected ? .white : FoodLoopColors.inkPrimary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9.5)
            .background {
                if isSelected {
                    Capsule()
                        .fill(FoodLoopColors.emeraldSignatureGradient)
                        .matchedGeometryEffect(id: "scannerSegment", in: segmentNamespace)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(FL.t("\(seg.localizedTitle) \(count) รายการ", "\(seg.localizedTitle), \(count) order(s)"))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    // MARK: - Realistic Counter Camera QR Scanner Studio

    private var counterScannerStudio: some View {
        VStack(spacing: 0) {
            // Optical Camera Viewport
            ZStack {
                if QRScannerCameraView.isHardwareScannerSupported {
                    QRScannerCameraView { scanned in
                        triggerOpticalLockAndVerify(payload: scanned, isManualRef: false)
                    }
                } else {
                    // Authentic dark optical camera sensor surface for Simulator / no-camera devices
                    ZStack {
                        LinearGradient(
                            colors: [Color(hex: 0x101413), Color(hex: 0x171D1B), Color(hex: 0x101413)],
                            startPoint: .top,
                            endPoint: .bottom
                        )

                        // Subtle torch ambient glow if user toggles flashlight preview
                        if isTorchOn {
                            RadialGradient(
                                colors: [Color(hex: 0xFFF7DC).opacity(0.16), .clear],
                                center: .center,
                                startRadius: 10,
                                endRadius: 150
                            )
                        }

                        // Subtle center lens calibration crosshair
                        ZStack {
                            Rectangle().fill(Color.white.opacity(0.08)).frame(width: 14, height: 1)
                            Rectangle().fill(Color.white.opacity(0.08)).frame(width: 1, height: 14)
                        }
                    }
                }

                // Recessed Dark Camera Cutout Scrim (evenOdd mask leaving crisp 152x152 scan window bright)
                GeometryReader { geo in
                    let windowSize: CGFloat = 152
                    let cutoutRect = CGRect(
                        x: (geo.size.width - windowSize) / 2,
                        y: (geo.size.height - windowSize) / 2 - 4,
                        width: windowSize,
                        height: windowSize
                    )
                    Path { path in
                        path.addRect(CGRect(origin: .zero, size: geo.size))
                        path.addRoundedRect(in: cutoutRect, cornerSize: CGSize(width: 16, height: 16))
                    }
                    .fill(Color.black.opacity(0.46), style: FillStyle(eoFill: true))
                }
                .allowsHitTesting(false)

                // Perfectly Symmetrical 4-Corner Optical Reticle (Emerald-to-Gold Halo + Laser Sweep)
                ZStack {
                    ScannerCornerBracketsShape(cornerRadius: 16, armLength: 28)
                        .stroke(
                            isOpticalLocked
                                ? AnyShapeStyle(Color(hex: 0x4ADE80))
                                : AnyShapeStyle(
                                    LinearGradient(
                                        colors: [Color(hex: 0x7CFF9E), Color(hex: 0xFFE57A), Color(hex: 0x7CFF9E)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                ),
                            style: StrokeStyle(lineWidth: 3.4, lineCap: .round, lineJoin: .round)
                        )
                        .frame(
                            width: isOpticalLocked ? 142 : 154,
                            height: isOpticalLocked ? 142 : 154
                        )
                        .shadow(color: (isOpticalLocked ? Color(hex: 0x4ADE80) : Color(hex: 0xFFE57A)).opacity(0.45), radius: 9)

                    if !reduceMotion && !isOpticalLocked {
                        Rectangle()
                            .fill(
                                LinearGradient(
                                    colors: [.clear, Color(hex: 0x7CFF9E), Color(hex: 0xFFE57A), Color(hex: 0x7CFF9E), .clear],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: 134, height: 2.5)
                            .shadow(color: Color(hex: 0x7CFF9E).opacity(0.65), radius: 6)
                            .offset(y: scanLineY)
                    }

                    if isOpticalLocked {
                        Image(systemName: "checkmark.circle.fill")
                            .flScaledFont(size: 38)
                            .foregroundStyle(Color(hex: 0x4ADE80))
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .offset(y: -4)
                .allowsHitTesting(false)

                // Top & Bottom Real Camera HUD Controls
                VStack {
                    HStack(spacing: 8) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(Color(hex: 0x4ADE80))
                                .frame(width: 6.5, height: 6.5)
                            Text(QRScannerCameraView.isHardwareScannerSupported
                                ? FL.t("กล้องสแกน QR", "QR Camera")
                                : FL.t("กล้องสแกน QR · พร้อมรับมอบ", "QR Scanner · Ready"))
                                .flScaledFont(size: 11, weight: .semibold)
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.52))
                        .clipShape(Capsule())

                        Spacer()

                        // Real Hardware Torch / Flash Button
                        Button {
                            FoodLoopHaptics.lightTap()
                            isTorchOn.toggle()
                            QRScannerCameraView.setTorch(enabled: isTorchOn)
                        } label: {
                            Image(systemName: isTorchOn ? "flashlight.on.fill" : "flashlight.off.fill")
                                .flScaledFont(size: 13, weight: .semibold)
                                .foregroundStyle(isTorchOn ? Color(hex: 0x111614) : .white)
                                .frame(width: 34, height: 34)
                                .background(isTorchOn ? Color(hex: 0xFDE68A) : Color.black.opacity(0.52))
                                .clipShape(Circle())
                        }
                        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.92, enableHaptic: false))
                        .accessibilityLabel(isTorchOn ? FL.t("ปิดไฟฉาย", "Turn off flashlight") : FL.t("เปิดไฟฉาย", "Turn on flashlight"))
                    }

                    Spacer()

                    // Bottom Viewfinder Guidance OR Native-Style Live Queue Detection Pill (Simulator)
                    if !QRScannerCameraView.isHardwareScannerSupported,
                       session.dependencies.isUsingLocalPilotEngine,
                       let nextOrder = workspaceVM.pendingReservations.sorted(by: { $0.pickupEndAt < $1.pickupEndAt }).first
                    {
                        let shortCode = shortReferenceTag(nextOrder.referenceCode)
                        Button {
                            triggerOpticalLockAndVerify(payload: nextOrder.referenceCode, isManualRef: true)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "qrcode.viewfinder")
                                    .font(.caption.weight(.semibold))
                                Text(FL.t(
                                    "สแกนคิวถัดไป (\(shortCode) · \(nextOrder.listingTitle))",
                                    "Scan Next (\(shortCode) · \(FL.listingTitle(nextOrder.listingTitle)))"
                                ))
                                    .font(.caption2.weight(.bold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(Color(hex: 0x0E3B23))
                            .padding(.horizontal, 13)
                            .padding(.vertical, 7.5)
                            .background(Color.white.opacity(0.94))
                            .clipShape(Capsule())
                            .shadow(color: .black.opacity(0.28), radius: 8, y: 3)
                        }
                        .disabled(workspaceVM.isVerifyingPickup || isOpticalLocked)
                        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
                    } else {
                        Text(FL.t(
                            "วาง QR Code ของผู้รับอาหารให้อยู่ในกรอบเพื่อตรวจสอบอัตโนมัติ",
                            "Align diner's pickup QR inside the frame to verify"
                        ))
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.white.opacity(0.86))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Color.black.opacity(0.48))
                            .clipShape(Capsule())
                    }
                }
                .padding(14)
            }
            .frame(height: 248)
            .clipped()

            // Clean Attached Fallback Footer for Manual Reference Entry (Dead Phone / Damaged Screen)
            VStack(spacing: 0) {
                Button {
                    FoodLoopHaptics.selectionTick()
                    withAnimation(FoodLoopSpring.snappy) {
                        showManualEntry.toggle()
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "keyboard")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(FoodLoopColors.forest)
                        Text(FL.t("กรอกรหัสจองด้วยมือ (กรณีสแกนไม่ได้)", "Enter Booking Code Manually"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                        Spacer()
                        Image(systemName: showManualEntry ? "chevron.up" : "chevron.down")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)
                    .background(FoodLoopColors.surface)
                }
                .buttonStyle(.plain)

                if showManualEntry {
                    Divider()
                    HStack(spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "number")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                            TextField(FL.t("เช่น #FL20261123-0034", "e.g., #FL20261123-0034"), text: $manualCodeInput)
                                .font(.subheadline.monospaced())
                                .textInputAutocapitalization(.characters)
                                .autocorrectionDisabled()
                                .foregroundStyle(FoodLoopColors.inkPrimary)
                            if !manualCodeInput.isEmpty {
                                Button {
                                    manualCodeInput = ""
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.caption)
                                        .foregroundStyle(FoodLoopColors.mutedInk)
                                }
                            }
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 10)
                        .background(FoodLoopColors.canvas)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(FoodLoopColors.border, lineWidth: 1)
                        )

                        Button {
                            let input = manualCodeInput.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !input.isEmpty else { return }
                            manualCodeInput = ""
                            let isRef = input.hasPrefix("#FL") || input.uppercased().hasPrefix("FL")
                            triggerOpticalLockAndVerify(payload: input, isManualRef: isRef)
                        } label: {
                            Group {
                                if workspaceVM.isVerifyingPickup {
                                    ProgressView().tint(.white).controlSize(.small)
                                } else {
                                    Text(FL.t("ยืนยัน", "Verify"))
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(.white)
                                }
                            }
                            .frame(width: 78, height: 42)
                            .background(FoodLoopColors.forest)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .disabled(manualCodeInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || workspaceVM.isVerifyingPickup)
                        .opacity(manualCodeInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1)
                        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
                    }
                    .padding(14)
                    .background(FoodLoopColors.surface)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(FoodLoopColors.border, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.08), radius: 14, y: 6)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.9).repeatForever(autoreverses: true)) {
                scanLineY = 58
            }
        }
    }

    private func triggerOpticalLockAndVerify(payload: String, isManualRef: Bool) {
        guard !workspaceVM.isVerifyingPickup else { return }
        FoodLoopHaptics.mediumTap()
        withAnimation(FoodLoopSpring.snappy) {
            isOpticalLocked = true
        }
        Task {
            try? await Task.sleep(for: .milliseconds(260))
            if isManualRef {
                await workspaceVM.verifyManualReference(payload, providerId: activeProviderId)
            } else {
                await workspaceVM.verifyScannedPayload(payload, providerId: activeProviderId)
            }
            if let outcome = workspaceVM.lastVerificationResult?.outcome {
                let spoken: String
                switch outcome {
                case .valid:
                    spoken = FL.t("ยืนยันการส่งมอบอาหารสำเร็จ", "Pickup verified successfully")
                case .alreadyUsed:
                    spoken = FL.t("คิวอาร์โค้ดนี้ถูกใช้งานไปแล้ว", "This QR code has already been used")
                case .expired:
                    spoken = FL.t("รายการจองนี้หมดเวลารับอาหารแล้ว", "This pickup window has expired")
                case .invalid:
                    spoken = FL.t("ไม่สามารถยืนยันคิวอาร์โค้ดนี้ได้", "Invalid pickup QR code")
                }
                FoodLoopSpeechAccessibilityManager.announce(spoken)
            }
            try? await Task.sleep(for: .milliseconds(450))
            withAnimation(FoodLoopSpring.snappy) {
                isOpticalLocked = false
            }
        }
    }

    private func shortReferenceTag(_ ref: String) -> String {
        if let tail = ref.split(separator: "-").last, !tail.isEmpty {
            return "#\(tail)"
        }
        return ref
    }

    // MARK: - Explicit 4-Outcome Verification Result Banner

    private func verificationResultCard(_ result: PickupVerificationResult) -> some View {
        let (title, bg, fg, icon): (String, Color, Color, String) = {
            switch result.outcome {
            case .valid:
                return (FL.t("VALID — ยืนยันการรับสำเร็จ!", "VALID — Pickup Confirmed!"), FoodLoopColors.leaf, .white, "checkmark.circle.fill")
            case .alreadyUsed:
                return (FL.t("ALREADY USED — QR นี้ถูกใช้แล้ว", "ALREADY USED — Duplicate Blocked"), FoodLoopColors.accent, .white, "exclamationmark.triangle.fill")
            case .expired:
                return (FL.t("EXPIRED — หมดเวลารับอาหาร", "EXPIRED — Pickup Window Ended"), FoodLoopColors.mutedInk, .white, "clock.badge.xmark.fill")
            case .invalid:
                return (FL.t("INVALID — ไม่สามารถยืนยันได้", "INVALID — Verification Failed"), FoodLoopColors.danger, .white, "xmark.octagon.fill")
            }
        }()

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .font(.title3.bold())
                Text(title)
                    .font(.headline)
                Spacer()
                Button {
                    withAnimation(FoodLoopSpring.snappy) {
                        workspaceVM.clearLastVerification()
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(fg.opacity(0.85))
                }
            }

            Text(localizedVerificationMessage(result))
                .font(.subheadline)

            if let receipt = result.receipt {
                Divider().overlay(fg.opacity(0.3))
                HStack {
                    Text(FL.t(
                        "\(receipt.listingTitle) · \(receipt.quantity) ชุด",
                        "\(FL.listingTitle(receipt.listingTitle)) · \(receipt.quantity) \(receipt.quantity == 1 ? "set" : "sets")"
                    ))
                        .font(.subheadline.bold())
                    Spacer()
                    Text(receipt.priceMode == .free
                        ? FL.t("ฟรี", "Free")
                        : FL.t(
                            "รับชำระ \(THBFormatter.format(satang: receipt.amountDueSatang))",
                            "Collect \(THBFormatter.format(satang: receipt.amountDueSatang))"
                        ))
                        .font(.caption.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.2))
                        .clipShape(Capsule())
                }
            }
        }
        .foregroundStyle(fg)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(bg)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: bg.opacity(0.25), radius: 10, y: 5)
        .transition(.scale(scale: 0.94).combined(with: .opacity))
        .onAppear {
            switch result.outcome {
            case .valid: FoodLoopHaptics.successBurst()
            case .alreadyUsed, .expired: FoodLoopHaptics.warningBuzz()
            case .invalid: FoodLoopHaptics.errorBuzz()
            }
        }
        .accessibilityElement(children: .combine)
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

    // MARK: - Realistic KDS-Aligned Queue Ticket Card

    private func reservationQueueCard(_ res: Reservation) -> some View {
        let isPending = res.status == .confirmed
        let matchedListing = workspaceVM.listings.first(where: { $0.id == res.listingId })
        let stage = simStore.stage(for: res)

        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Text(res.referenceCode)
                    .font(.caption.weight(.bold).monospaced())
                    .foregroundStyle(FoodLoopColors.forest)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
                    .background(FoodLoopColors.mint)
                    .clipShape(Capsule())

                Label(FL.t("ถึง \(BangkokDateFormatter.timeString(res.pickupEndAt)) น.", "Until \(FL.timeString(res.pickupEndAt))"), systemImage: "clock")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(FoodLoopColors.inkSecondary)

                Spacer()

                FoodLoopBadge(isPending ? .reserved : .completed, compact: true)
            }

            HStack(alignment: .center, spacing: 12) {
                FoodListingImageView(
                    category: matchedListing?.category ?? .cookedMeal,
                    imagePath: matchedListing?.primaryImagePath,
                    height: 54
                )
                .frame(width: 54, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(FL.listingTitle(res.listingTitle))
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(FoodLoopColors.inkPrimary)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(FL.t("×\(res.quantity) ชุด", "×\(res.quantity)"))
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(FoodLoopColors.forest)
                    }

                    HStack(spacing: 6) {
                        if let paidTx = paymentManager.transaction(forReservationId: res.id), paidTx.status == .paid {
                            Text(FL.t("ชำระพร้อมเพย์แล้ว ✓", "Paid via PromptPay ✓"))
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Color(hex: 0x16427A))
                        } else {
                            Text(res.priceMode == .free ? FL.t("แจกฟรี", "Free") : THBFormatter.format(satang: res.amountDueSatang))
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(res.priceMode == .free ? FoodLoopColors.leaf : FoodLoopColors.accentDeep)
                        }

                        if let listing = matchedListing {
                            Text("·")
                                .foregroundStyle(FoodLoopColors.mutedInk)
                            Text(FL.storageMethod(listing.storageMethod))
                                .font(.caption2)
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                                .lineLimit(1)
                        }
                    }
                }
            }

            if isPending {
                // Clean 4-step prep progress indicator
                HStack(spacing: 4) {
                    ForEach([FoodPreparationStage.orderReceived, .preparingInKitchen, .safetyCheckedAndPacked, .readyAtCounter], id: \.self) { step in
                        Capsule()
                            .fill(stage.rawValue >= step.rawValue ? FoodLoopColors.forest : FoodLoopColors.border.opacity(0.7))
                            .frame(height: 3.5)
                    }
                }

                HStack(spacing: 8) {
                    if stage.rawValue < FoodPreparationStage.readyAtCounter.rawValue {
                        Button {
                            FoodLoopHaptics.mediumTap()
                            Task {
                                _ = await workspaceVM.advanceKDSStage(for: res, simStore: simStore)
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: stage == .safetyCheckedAndPacked ? "bell.badge" : "arrow.forward.circle.fill")
                                    .font(.caption2.weight(.semibold))
                                Text(FL.prepStageAction(stage))
                                    .font(.caption2.weight(.bold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(FoodLoopColors.forest)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
                    } else {
                        Button {
                            triggerOpticalLockAndVerify(payload: res.referenceCode, isManualRef: true)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "qrcode.viewfinder")
                                    .font(.caption2.weight(.semibold))
                                Text(FL.t("ยืนยันส่งมอบอาหาร", "Confirm Handover"))
                                    .font(.caption2.weight(.bold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(FoodLoopColors.leaf)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
                    }

                    Button {
                        FoodLoopHaptics.lightTap()
                        simulationReservation = res
                    } label: {
                        Image(systemName: "play.circle")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(FoodLoopColors.forest)
                            .frame(width: 34, height: 34)
                            .background(FoodLoopColors.mint.opacity(0.75))
                            .clipShape(Circle())
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.94, enableHaptic: false))
                    .accessibilityLabel(FL.t("ดูจำลองขั้นตอนการเตรียม", "Preview kitchen prep workflow"))
                }
            }
        }
        .padding(14)
        .foodLoopCard()
    }
}
