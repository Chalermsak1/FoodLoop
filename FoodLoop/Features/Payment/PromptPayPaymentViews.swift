import SwiftUI
import UIKit

// MARK: - Brand Palette Accents for Authentic Thai PromptPay QR

private enum PromptPayColors {
    static let thaiQRNavy = Color(hex: 0x113566)
    static let thaiQRDeep = Color(hex: 0x0B2347)
    static let thaiQRInk = Color.adaptive(lightHex: 0x113566, darkHex: 0x7CC5FF)
    static let thaiQRBlueTint = Color.adaptive(lightHex: 0xEBF3FC, darkHex: 0x16293D)
}

@MainActor
private func localizedPromptPayProxy(_ raw: String) -> String {
    guard FL.isEnglish else { return raw }
    return raw.replacingOccurrences(of: "(บจก. ครัวใจดี ฟู้ดลูป)", with: "(Krua Jai Dee Co., Ltd.)")
}

@MainActor
private func localizedRefundReason(_ raw: String) -> String {
    guard FL.isEnglish else { return raw }
    switch raw {
    case "ยกเลิกการจองก่อนเวลาเริ่มรับอาหาร (คืนเงินพร้อมเพย์อัตโนมัติ)":
        return "Cancelled before pickup window (PromptPay auto-refund)"
    case "คืนเงินอัตโนมัติ":
        return "Automatic PromptPay refund"
    default:
        return raw
    }
}

// MARK: - 1. Dynamic Thai PromptPay QR Checkout Sheet

public struct PromptPayCheckoutSheet: View {
    private enum VerificationPhase: Equatable {
        case awaitingScan
        case checkingBank
        case paidSuccess(slipNumber: String)
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let listing: FoodListing
    let quantity: Int
    let requestId: String
    @Bindable var session: AppSessionViewModel
    let onCompleted: (PickupPass, PromptPayTransaction) -> Void

    @State private var paymentManager = PromptPayPaymentManager.shared
    @State private var couponStore = FoodLoopCouponStore.shared
    @State private var selectedCouponId: String?
    @State private var showCouponPickerSheet = false
    @State private var transaction: PromptPayTransaction?
    @State private var selectedBank: SimulatedThaiBank = .kPlus
    @State private var isQRExpired: Bool = false
    @State private var phase: VerificationPhase = .awaitingScan
    @State private var scanLaserY: CGFloat = -78
    @State private var isSavingQRToPhotos: Bool = false
    @State private var toastText: String?
    @State private var errorMessage: String?

    public init(
        listing: FoodListing,
        quantity: Int,
        requestId: String,
        session: AppSessionViewModel,
        onCompleted: @escaping (PickupPass, PromptPayTransaction) -> Void
    ) {
        self.listing = listing
        self.quantity = quantity
        self.requestId = requestId
        self.session = session
        self.onCompleted = onCompleted
    }

    private var subtotalSatang: Int {
        max(0, listing.offerPriceSatang * quantity)
    }

    private var activeCoupon: FoodLoopCoupon? {
        guard let id = selectedCouponId else { return nil }
        return couponStore.allCoupons.first(where: { $0.id == id })
    }

    private var appliedCouponDiscountSatang: Int {
        guard let coupon = activeCoupon else { return 0 }
        return couponStore.discountSatang(for: coupon, listing: listing, quantity: quantity)
    }

    private var totalSatang: Int {
        max(0, subtotalSatang - appliedCouponDiscountSatang)
    }

    private var originalTotalSatang: Int? {
        if let orig = listing.originalPriceSatang, orig * quantity > totalSatang {
            return orig * quantity
        }
        return appliedCouponDiscountSatang > 0 ? subtotalSatang : nil
    }

    private var savedSatang: Int {
        guard let orig = originalTotalSatang else { return 0 }
        return max(0, orig - totalSatang)
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                FoodLoopColors.canvas.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 16) {
                        thaiQRHeaderCard
                        orderAmountSummaryCard
                        dynamicQRCard

                        if let errorMessage {
                            HStack(spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                Text(errorMessage)
                                    .font(.caption.weight(.medium))
                            }
                            .foregroundStyle(FoodLoopColors.danger)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(FoodLoopColors.dangerSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        // Escrow & Automatic Refund Assurance Note
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "checkmark.shield.fill")
                                .font(.subheadline)
                                .foregroundStyle(FoodLoopColors.forest)
                                .padding(.top, 1)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(FL.t("คุ้มครองการชำระเงินด้วยระบบ FoodLoop Escrow", "Protected by FoodLoop Escrow"))
                                    .font(.caption.bold())
                                    .foregroundStyle(FoodLoopColors.inkPrimary)
                                Text(FL.t(
                                    "เงินจะพักไว้อย่างปลอดภัยจนกว่าร้านจะสแกน QR ส่งมอบอาหาร หากยกเลิกก่อนเวลาเริ่มรับ ระบบคืนเงินพร้อมเพย์ให้อัตโนมัติ",
                                    "Funds are held securely until QR pickup handover. Cancelling before the pickup window opens triggers an automatic PromptPay refund."
                                ))
                                    .font(.caption2)
                                    .foregroundStyle(FoodLoopColors.inkSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(14)
                        .background(FoodLoopColors.mint.opacity(0.65))
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .padding(16)
                    .padding(.bottom, 12)
                }

                // Live Payment Verification Overlay
                if phase != .awaitingScan {
                    verificationProgressOverlay
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }

                // Subtle Copy / Save Toast
                if let toastText {
                    VStack {
                        FoodLoopToastBanner(icon: "checkmark.circle.fill", message: toastText, tint: FoodLoopColors.forest)
                            .padding(.top, 8)
                        Spacer()
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .safeAreaInset(edge: .bottom) {
                if phase == .awaitingScan {
                    simulatedBankPaymentDock
                }
            }
            .navigationTitle(FL.t("ชำระเงินผ่านพร้อมเพย์", "PromptPay Checkout"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(FL.t("ยกเลิก", "Cancel")) { dismiss() }
                        .disabled(phase != .awaitingScan)
                }
            }
            .onAppear {
                if selectedCouponId == nil,
                   let best = couponStore.bestEligibleClaimedCoupon(for: listing, quantity: quantity)
                {
                    selectedCouponId = best.id
                }
                if transaction == nil {
                    let uid = session.currentUser?.id ?? "guest"
                    transaction = paymentManager.createPendingCheckout(
                        listing: listing,
                        quantity: quantity,
                        seekerUid: uid,
                        discountSatang: appliedCouponDiscountSatang
                    )
                }
                if !reduceMotion {
                    withAnimation(.easeInOut(duration: 2.0).repeatForever(autoreverses: true)) {
                        scanLaserY = 78
                    }
                }
            }
            .onChange(of: selectedCouponId) { _, _ in
                if let txId = transaction?.id,
                   let updated = paymentManager.updatePendingCheckoutAmount(txId, amountSatang: totalSatang)
                {
                    transaction = updated
                }
            }
            .sheet(isPresented: $showCouponPickerSheet) {
                checkoutCouponPickerSheet
            }
            .task(id: transaction?.expiresAt) {
                guard let expiresAt = transaction?.expiresAt else {
                    isQRExpired = false
                    return
                }
                let remaining = expiresAt.timeIntervalSinceNow
                if remaining <= 0 {
                    isQRExpired = true
                    return
                }
                isQRExpired = false
                try? await Task.sleep(for: .seconds(remaining))
                guard !Task.isCancelled else { return }
                withAnimation(FoodLoopSpring.snappy) {
                    isQRExpired = true
                }
            }
        }
        .presentationDetents([.large])
    }

    // MARK: Subviews

    private var thaiQRHeaderCard: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white)
                    .frame(width: 44, height: 44)
                Image(systemName: "qrcode.viewfinder")
                    .font(.title3.bold())
                    .foregroundStyle(PromptPayColors.thaiQRNavy)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text("THAI QR PAYMENT")
                        .flScaledFont(size: 10.5, weight: .heavy, design: .rounded)
                        .tracking(0.4)
                        .foregroundStyle(Color(hex: 0x9AD1FF))
                        .lineLimit(1)
                    Text("·")
                        .foregroundStyle(.white.opacity(0.6))
                    Text(FL.t("พร้อมเพย์", "PromptPay"))
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                .minimumScaleFactor(0.85)
                Text(FL.t("สแกนจ่ายได้ทุกแอปธนาคารในไทย", "Scan with any Thai banking app"))
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.white.opacity(0.84))
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Text(FL.t("฿0 ค่าธรรมเนียม", "฿0 Fee"))
                .flScaledFont(size: 9.5, weight: .bold)
                .foregroundStyle(Color(hex: 0x0E3D23))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color(hex: 0x8CF7AE))
                .clipShape(Capsule())
        }
        .padding(14)
        .background(
            LinearGradient(
                colors: [PromptPayColors.thaiQRDeep, PromptPayColors.thaiQRNavy, FoodLoopColors.forest],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: PromptPayColors.thaiQRNavy.opacity(0.22), radius: 12, y: 5)
    }

    private var orderAmountSummaryCard: some View {
        VStack(spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(FL.listingTitle(listing.title))
                        .font(.subheadline.bold())
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text(FL.t("\(listing.providerName) · \(quantity) ชุด", "\(FL.providerName(listing.providerName)) · \(quantity) \(quantity == 1 ? "set" : "sets")"))
                        .font(.caption)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text(THBFormatter.format(satang: totalSatang))
                        .font(.title2.weight(.heavy).monospacedDigit())
                        .foregroundStyle(PromptPayColors.thaiQRInk)
                    if let orig = originalTotalSatang {
                        HStack(spacing: 4) {
                            Text(THBFormatter.format(satang: orig))
                                .font(.caption2)
                                .strikethrough()
                                .foregroundStyle(FoodLoopColors.mutedInk)
                            Text(FL.t("ประหยัด \(THBFormatter.format(satang: savedSatang))", "Save \(THBFormatter.format(satang: savedSatang))"))
                                .flScaledFont(size: 10, weight: .bold)
                                .foregroundStyle(FoodLoopColors.forest)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(FoodLoopColors.mint)
                                .clipShape(Capsule())
                        }
                    }
                }
            }

            Divider()

            // Interactive FoodLoop Discount Coupon Row (Auto-applied or 1-tap Picker)
            Button {
                FoodLoopHaptics.lightTap()
                showCouponPickerSheet = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "ticket.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(appliedCouponDiscountSatang > 0 ? FoodLoopColors.forest : FoodLoopColors.danger)
                        .frame(width: 26, height: 26)
                        .background(appliedCouponDiscountSatang > 0 ? FoodLoopColors.mint : FoodLoopColors.dangerSurface)
                        .clipShape(Circle())

                    if let coupon = activeCoupon, appliedCouponDiscountSatang > 0 {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(FL.t("ใช้คูปอง \(coupon.code) แล้ว", "Voucher \(coupon.code) applied"))
                                .font(.caption.bold())
                                .foregroundStyle(FoodLoopColors.forest)
                            Text(coupon.title)
                                .font(.caption2)
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Text("-\(THBFormatter.format(satang: appliedCouponDiscountSatang))")
                            .font(.caption.weight(.heavy).monospacedDigit())
                            .foregroundStyle(FoodLoopColors.forest)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(FoodLoopColors.mint)
                            .clipShape(Capsule())
                    } else {
                        let eligibleCount = couponStore.allCoupons.filter {
                            couponStore.discountSatang(for: $0, listing: listing, quantity: quantity) > 0
                        }.count
                        VStack(alignment: .leading, spacing: 1) {
                            Text(FL.t("คูปองส่วนลด FoodLoop", "FoodLoop Discount Voucher"))
                                .font(.caption.bold())
                                .foregroundStyle(FoodLoopColors.inkPrimary)
                            Text(
                                eligibleCount > 0
                                    ? FL.t("มี \(eligibleCount) คูปองที่ใช้กับรายการนี้ได้", "\(eligibleCount) eligible vouchers available")
                                    : FL.t("แตะเพื่อกรอกโค้ดหรือดูคูปอง", "Tap to enter a code or view vouchers")
                            )
                            .font(.caption2)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                        }
                        Spacer()
                        Text(FL.t("เลือกโค้ด", "Apply"))
                            .font(.caption2.bold())
                            .foregroundStyle(FoodLoopColors.forest)
                    }

                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(FoodLoopColors.mutedInk)
                }
            }
            .buttonStyle(.plain)
        }
        .padding(15)
        .foodLoopCard()
    }

    private var checkoutCouponPickerSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if selectedCouponId != nil {
                        Button(role: .destructive) {
                            FoodLoopHaptics.selectionTick()
                            selectedCouponId = nil
                            showCouponPickerSheet = false
                        } label: {
                            HStack {
                                Image(systemName: "xmark.circle.fill")
                                Text(FL.t("ไม่ใช้คูปองส่วนลดสำหรับรายการนี้", "Remove voucher from this order"))
                                    .font(.caption.bold())
                                Spacer()
                            }
                            .foregroundStyle(FoodLoopColors.danger)
                            .padding(12)
                            .background(FoodLoopColors.dangerSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }

                    ForEach(couponStore.allCoupons) { coupon in
                        let discount = couponStore.discountSatang(for: coupon, listing: listing, quantity: quantity)
                        let isEligible = discount > 0
                        let isSelected = selectedCouponId == coupon.id
                        let isRedeemed = couponStore.isRedeemed(coupon.id)
                        let accent = Color(hex: coupon.accentHex)
                        let accent2 = Color(hex: coupon.secondaryHex)

                        Button {
                            guard isEligible && !isRedeemed else { return }
                            FoodLoopHaptics.successBurst()
                            _ = couponStore.claimCoupon(id: coupon.id)
                            selectedCouponId = coupon.id
                            showCouponPickerSheet = false
                        } label: {
                            HStack(spacing: 12) {
                                VStack(spacing: 2.5) {
                                    Text(coupon.valueLabel)
                                        .font(.caption.weight(.black))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)
                                    Text(coupon.code)
                                        .font(.system(size: 8.5, weight: .heavy, design: .monospaced))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1.5)
                                        .background(Color.white.opacity(0.22))
                                        .clipShape(Capsule())
                                }
                                .frame(width: 82, height: 60)
                                .background(
                                    Group {
                                        if isEligible {
                                            LinearGradient(
                                                colors: [accent, accent2],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            )
                                        } else {
                                            FoodLoopColors.mutedInk
                                        }
                                    }
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                                .shadow(color: isEligible ? accent.opacity(0.24) : .clear, radius: 4, y: 2)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(coupon.title)
                                        .font(.subheadline.bold())
                                        .foregroundStyle(isEligible ? FoodLoopColors.inkPrimary : FoodLoopColors.mutedInk)
                                    Text(coupon.condition)
                                        .font(.caption2)
                                        .foregroundStyle(FoodLoopColors.inkSecondary)
                                    if isEligible {
                                        Text(FL.t("ลดเพิ่มทันที \(THBFormatter.format(satang: discount))", "Saves \(THBFormatter.format(satang: discount)) on this order"))
                                            .font(.caption2.bold())
                                            .foregroundStyle(Color(hex: 0x16854E))
                                    } else if isRedeemed {
                                        Text(FL.t("ใช้สิทธิ์ไปแล้ว", "Already redeemed"))
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(FoodLoopColors.mutedInk)
                                    } else {
                                        Text(FL.t("ยังไม่ตรงเงื่อนไขขั้นต่ำหรือหมวดหมู่", "Order does not meet min spend or category"))
                                            .font(.caption2)
                                            .foregroundStyle(FoodLoopColors.mutedInk)
                                    }
                                }

                                Spacer()

                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.title3)
                                        .foregroundStyle(FoodLoopColors.forest)
                                } else if isEligible {
                                    Text(FL.t("ใช้เลย", "Use"))
                                        .font(.caption.bold())
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 6)
                                        .background(FoodLoopColors.forest)
                                        .clipShape(Capsule())
                                }
                            }
                            .padding(12)
                            .background(FoodLoopColors.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(isSelected ? FoodLoopColors.forest : FoodLoopColors.border, lineWidth: isSelected ? 1.8 : 1)
                            )
                            .opacity(isEligible ? 1.0 : 0.62)
                        }
                        .buttonStyle(.plain)
                        .disabled(!isEligible || isRedeemed)
                    }
                }
                .padding(16)
            }
            .background(FoodLoopColors.canvas)
            .navigationTitle(FL.t("เลือกคูปองส่วนลด", "Choose Voucher"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(FL.t("ปิด", "Done")) { showCouponPickerSheet = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var dynamicQRCard: some View {
        VStack(spacing: 14) {
            // Isolated 1-second leaf expiry countdown pill (zero root view re-renders per second)
            PromptPayExpiryCountdownPill(
                expiresAt: transaction?.expiresAt ?? Date().addingTimeInterval(900),
                isExpired: isQRExpired
            )

            // Dynamic EMVCo Thai PromptPay QR Frame
            if let tx = transaction {
                ZStack {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color.white)
                        .frame(width: 214, height: 214)
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .stroke(PromptPayColors.thaiQRNavy.opacity(0.18), lineWidth: 1.5)
                        )
                        .shadow(color: PromptPayColors.thaiQRNavy.opacity(0.08), radius: 10, y: 4)

                    if let qrImg = QRCodeGenerator.generateImage(from: tx.emvPayload, scale: 10) {
                        Image(uiImage: qrImg)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 184, height: 184)
                            .opacity(isQRExpired ? 0.25 : 1.0)
                    }

                    // Center Co-Branded Thai QR Emblem
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.white)
                            .frame(width: 34, height: 34)
                            .shadow(color: .black.opacity(0.12), radius: 3, y: 1)
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(PromptPayColors.thaiQRNavy)
                            .frame(width: 28, height: 28)
                        Image(systemName: "leaf.fill")
                            .flScaledFont(size: 13, weight: .bold)
                            .foregroundStyle(Color(hex: 0x7CFF9E))
                    }

                    // Subtle scanning shimmer beam
                    if !isQRExpired && !reduceMotion {
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [.clear, FoodLoopColors.leaf.opacity(0.70), .clear],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: 176, height: 2.5)
                            .offset(y: scanLaserY)
                    }

                    if isQRExpired {
                        Button {
                            FoodLoopHaptics.mediumTap()
                            isQRExpired = false
                            transaction = paymentManager.refreshPendingCheckout(tx.id)
                        } label: {
                            Label(FL.t("สร้าง QR ใหม่", "Regenerate QR"), systemImage: "arrow.clockwise")
                                .font(.caption.bold())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(PromptPayColors.thaiQRNavy)
                                .clipShape(Capsule())
                        }
                    }
                }

                // Merchant Escrow PromptPay Metadata
                VStack(spacing: 4) {
                    Text(FL.t("โอนผ่าน FoodLoop (พักเงินปลอดภัยจนกว่าจะรับของ)", "Paid via FoodLoop (Escrow-protected until pickup)"))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text("PromptPay ID: \(localizedPromptPayProxy(tx.promptPayProxyMasked))")
                        .font(.caption2.monospaced())
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                    Text(FL.t("รหัสอ้างอิง: \(tx.referenceCode)", "Reference: \(tx.referenceCode)"))
                        .font(.caption2.bold().monospaced())
                        .foregroundStyle(PromptPayColors.thaiQRInk)
                }

                // Utility Buttons: Save QR to Photos (ImageRenderer + PHPhotoLibrary) + Copy Ref
                HStack(spacing: 10) {
                    Button {
                        guard !isSavingQRToPhotos else { return }
                        FoodLoopHaptics.lightTap()
                        Task {
                            isSavingQRToPhotos = true
                            let outcome = await PromptPayQRPhotoExporter.saveToPhotoLibrary(transaction: tx)
                            isSavingQRToPhotos = false
                            switch outcome {
                            case .saved:
                                FoodLoopHaptics.successBurst()
                            case .permissionDenied, .renderFailed, .saveFailed:
                                FoodLoopHaptics.errorBuzz()
                            }
                            showToast(outcome.localizedMessage)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if isSavingQRToPhotos {
                                ProgressView()
                                    .controlSize(.mini)
                                    .tint(PromptPayColors.thaiQRInk)
                            } else {
                                Image(systemName: "square.and.arrow.down")
                            }
                            Text(isSavingQRToPhotos ? FL.t("กำลังบันทึก...", "Saving...") : FL.t("บันทึกภาพ QR", "Save QR"))
                        }
                        .font(.caption.bold())
                        .foregroundStyle(PromptPayColors.thaiQRInk)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(PromptPayColors.thaiQRBlueTint)
                        .clipShape(Capsule())
                    }
                    .disabled(isSavingQRToPhotos)
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))

                    Button {
                        FoodLoopHaptics.lightTap()
                        UIPasteboard.general.string = tx.referenceCode
                        showToast(FL.t("คัดลอกรหัสอ้างอิง \(tx.referenceCode) แล้ว", "Copied ref \(tx.referenceCode)"))
                    } label: {
                        Label(FL.t("คัดลอกรหัสอ้างอิง", "Copy Ref"), systemImage: "doc.on.doc")
                            .font(.caption.bold())
                            .foregroundStyle(FoodLoopColors.forest)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(FoodLoopColors.mint)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .foodLoopCard()
    }

    private var simulatedBankPaymentDock: some View {
        VStack(spacing: 10) {
            HStack {
                Label(FL.t("จำลองสแกนจ่ายผ่านแอปธนาคาร", "Simulate Thai Banking App"), systemImage: "iphone.radiowaves.left.and.right")
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                Spacer()
                Text("Pre-Rollout Sim")
                    .flScaledFont(size: 10, weight: .bold)
                    .foregroundStyle(FoodLoopColors.forest)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(FoodLoopColors.mint)
                    .clipShape(Capsule())
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(SimulatedThaiBank.allCases) { bank in
                        let isSelected = selectedBank == bank
                        Button {
                            FoodLoopHaptics.selectionTick()
                            withAnimation(FoodLoopSpring.snappy) {
                                selectedBank = bank
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(isSelected ? Color.white : Color(hex: bank.accentHex))
                                    .frame(width: 8, height: 8)
                                Text(bank.rawValue)
                                    .font(.caption2.weight(.bold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(isSelected ? .white : FoodLoopColors.inkPrimary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(isSelected ? Color(hex: bank.accentHex) : FoodLoopColors.surface)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(isSelected ? .clear : FoodLoopColors.border, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Button {
                FoodLoopHaptics.mediumTap()
                Task { await simulatePromptPayPayment() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.subheadline.bold())
                    Text(FL.t(
                        "จำลองโอนผ่าน \(selectedBank.rawValue) · \(THBFormatter.format(satang: totalSatang))",
                        "Pay via \(selectedBank.rawValue) · \(THBFormatter.format(satang: totalSatang))"
                    ))
                        .font(.subheadline.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(
                    LinearGradient(
                        colors: [PromptPayColors.thaiQRNavy, FoodLoopColors.forest],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .clipShape(Capsule())
                .shimmerSweep()
                .shadow(color: PromptPayColors.thaiQRNavy.opacity(0.28), radius: 10, y: 5)
            }
            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
            .disabled(isQRExpired)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .background(FoodLoopColors.surface.opacity(0.97))
        .overlay(alignment: .top) { Divider() }
    }

    private var verificationProgressOverlay: some View {
        ZStack {
            Color.black.opacity(0.38).ignoresSafeArea()

            VStack(spacing: 16) {
                switch phase {
                case .awaitingScan:
                    EmptyView()
                case .checkingBank:
                    ProgressView()
                        .scaleEffect(1.35)
                        .tint(PromptPayColors.thaiQRInk)
                        .padding(.top, 6)
                    Text(FL.t("กำลังเช็กยอดโอนพร้อมเพย์ให้คุณ...", "Confirming your PromptPay transfer..."))
                        .font(.headline.bold())
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text(FL.t(
                        "เชื่อมต่อกับ \(selectedBank.rawValue) · ยอด \(THBFormatter.format(satang: totalSatang))",
                        "Connecting to \(selectedBank.rawValue) · \(THBFormatter.format(satang: totalSatang))"
                    ))
                        .font(.caption)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                case .paidSuccess(let slipNumber):
                    ZStack {
                        Circle()
                            .fill(FoodLoopColors.mint)
                            .frame(width: 72, height: 72)
                        Image(systemName: "checkmark.seal.fill")
                            .flScaledFont(size: 38)
                            .foregroundStyle(FoodLoopColors.leaf)
                    }
                    Text(FL.t("ชำระผ่านพร้อมเพย์สำเร็จ!", "PromptPay Confirmed!"))
                        .font(.title3.bold())
                        .foregroundStyle(FoodLoopColors.forest)
                    Text("\(THBFormatter.format(satang: totalSatang)) · \(selectedBank.rawValue)")
                        .font(.subheadline.bold().monospacedDigit())
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text(FL.t("เลขที่สลิป: \(slipNumber)", "Slip No: \(slipNumber)"))
                        .font(.caption.monospaced())
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(FoodLoopColors.canvas)
                        .clipShape(Capsule())
                    Text(FL.t("กำลังสร้าง QR รับอาหารให้คุณเลย...", "Getting your pickup QR ready..."))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(FoodLoopColors.forest)
                }
            }
            .padding(26)
            .frame(maxWidth: 310)
            .background(FoodLoopColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .shadow(color: .black.opacity(0.24), radius: 22, y: 10)
        }
    }

    // MARK: Actions

    private func simulatePromptPayPayment() async {
        guard let tx = transaction else { return }
        errorMessage = nil
        withAnimation(FoodLoopSpring.snappy) {
            phase = .checkingBank
        }

        // Brief realistic PromptPay clearing animation
        try? await Task.sleep(for: .milliseconds(850))

        do {
            // Create a verified server PromptPay checkout intent when connected to live Firebase
            var serverIntentId: String? = nil
            if !session.dependencies.isUsingLocalPilotEngine {
                if let intent = try? await session.dependencies.reservationRepository.createPromptPayCheckoutIntent(
                    listingId: listing.id,
                    quantity: quantity,
                    couponCode: activeCoupon?.code
                ) {
                    serverIntentId = intent.id
                }
            }

            // Atomically reserve stock with server-side coupon validation & idempotent requestId
            let pass = try await session.dependencies.reserveFoodUseCase.execute(
                listing: listing,
                quantity: quantity,
                requestId: requestId,
                couponCode: activeCoupon?.code,
                paymentIntentId: serverIntentId
            )

            let confirmedTx = paymentManager.confirmSimulatedPayment(
                transactionId: tx.id,
                bank: selectedBank,
                reservation: pass.reservation
            ) ?? tx

            if let appliedId = selectedCouponId, appliedCouponDiscountSatang > 0 {
                couponStore.markRedeemed(id: appliedId)
            }

            FoodLoopHaptics.successBurst()
            withAnimation(FoodLoopSpring.bouncy) {
                phase = .paidSuccess(slipNumber: confirmedTx.slipNumber ?? confirmedTx.referenceCode)
            }

            try? await Task.sleep(for: .milliseconds(950))
            dismiss()
            onCompleted(pass, confirmedTx)
        } catch {
            FoodLoopHaptics.errorBuzz()
            withAnimation(FoodLoopSpring.snappy) {
                phase = .awaitingScan
            }
            errorMessage = FirebaseBootstrap.mapError(error).localizedDescription
        }
    }

    private func showToast(_ text: String) {
        withAnimation(FoodLoopSpring.bouncy) {
            toastText = text
        }
        Task {
            try? await Task.sleep(for: .seconds(2.0))
            withAnimation(FoodLoopSpring.snappy) {
                if toastText == text { toastText = nil }
            }
        }
    }
}

/// Isolated 1-second countdown badge powered by `TimelineView` so ticking seconds never
/// re-render `PromptPayCheckoutSheet` or regenerate the PromptPay QR bitmap every second.
private struct PromptPayExpiryCountdownPill: View {
    let expiresAt: Date
    let isExpired: Bool

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = max(0, Int(expiresAt.timeIntervalSince(context.date)))
            let expiredNow = isExpired || remaining <= 0
            let mins = remaining / 60
            let secs = remaining % 60
            let label = String(format: "%02d:%02d", mins, secs)

            HStack(spacing: 6) {
                Image(systemName: expiredNow ? "clock.badge.exclamationmark" : "clock.fill")
                    .font(.caption.bold())
                Text(
                    expiredNow
                        ? FL.t("QR พร้อมเพย์หมดอายุแล้ว", "PromptPay QR Expired")
                        : FL.t("กรุณาชำระภายใน \(label) นาที", "Pay within \(label)")
                )
                .font(.caption.weight(.bold).monospacedDigit())
                .contentTransition(.numericText())
            }
            .foregroundStyle(expiredNow ? FoodLoopColors.danger : PromptPayColors.thaiQRInk)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(expiredNow ? FoodLoopColors.dangerSurface : PromptPayColors.thaiQRBlueTint)
            .clipShape(Capsule())
        }
    }
}

// MARK: - 2. Thai PromptPay Digital E-Slip Receipt Sheet

public struct PromptPayReceiptSheet: View {
    @Environment(\.dismiss) private var dismiss
    let transaction: PromptPayTransaction

    public init(transaction: PromptPayTransaction) {
        self.transaction = transaction
    }

    private var isRefunded: Bool {
        transaction.status == .refunded
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Bank-Style E-Slip Card
                    VStack(spacing: 16) {
                        // Top Brand & Status Crest
                        VStack(spacing: 8) {
                            ZStack {
                                Circle()
                                    .fill(isRefunded ? FoodLoopColors.cream : FoodLoopColors.mint)
                                    .frame(width: 64, height: 64)
                                Image(systemName: isRefunded ? "arrow.uturn.backward.circle.fill" : "checkmark.seal.fill")
                                    .flScaledFont(size: 32)
                                    .foregroundStyle(isRefunded ? FoodLoopColors.accentDeep : FoodLoopColors.leaf)
                            }

                            Text(isRefunded ? FL.t("คืนเงินพร้อมเพย์สำเร็จ", "PromptPay Refunded") : FL.t("ชำระเงินผ่านพร้อมเพย์สำเร็จ", "PromptPay Payment Successful"))
                                .font(.title3.bold())
                                .foregroundStyle(isRefunded ? FoodLoopColors.accentDeep : FoodLoopColors.forest)

                            Text(BangkokDateFormatter.pickupUntilString(transaction.refundedAt ?? transaction.paidAt ?? transaction.createdAt))
                                .font(.caption)
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                        }

                        // Exact THB Amount
                        VStack(spacing: 4) {
                            Text(THBFormatter.format(satang: transaction.amountSatang))
                                .flScaledFont(size: 34, weight: .heavy, design: .rounded, monospacedDigit: true)
                                .foregroundStyle(PromptPayColors.thaiQRInk)
                            if transaction.savedSatang > 0 && !isRefunded {
                                Text(FL.t(
                                    "ประหยัดไป \(THBFormatter.format(satang: transaction.savedSatang)) จากราคาปกติ",
                                    "Saved \(THBFormatter.format(satang: transaction.savedSatang)) off regular price"
                                ))
                                    .font(.caption2.bold())
                                    .foregroundStyle(FoodLoopColors.forest)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(FoodLoopColors.mint)
                                    .clipShape(Capsule())
                            }
                        }

                        Divider()

                        // E-Slip Metadata Rows
                        VStack(spacing: 10) {
                            slipRow(
                                label: FL.t("รายการอาหาร", "Meal Item"),
                                value: FL.t(
                                    "\(transaction.listingTitle) (\(transaction.quantity) ชุด)",
                                    "\(FL.listingTitle(transaction.listingTitle)) (\(transaction.quantity) \(transaction.quantity == 1 ? "set" : "sets"))"
                                )
                            )
                            slipRow(label: FL.t("ร้านค้าพันธมิตร", "Partner Store"), value: FL.providerName(transaction.providerName))
                            slipRow(label: FL.t("ผู้รับโอน (Escrow)", "Payee (Escrow)"), value: FL.t("บจก. ฟู้ดลูป ไทยแลนด์", "FoodLoop Thailand Co., Ltd."))
                            slipRow(label: "PromptPay ID", value: localizedPromptPayProxy(transaction.promptPayProxyMasked), monospaced: true)
                            if let bank = transaction.payerBankName {
                                slipRow(label: FL.t("ชำระผ่านแอปธนาคาร", "Paid via Bank App"), value: bank)
                            }
                            if let resRef = transaction.reservationReferenceCode {
                                slipRow(label: FL.t("หมายเลขการจอง", "Booking Ref"), value: resRef, monospaced: true)
                            }
                            slipRow(label: FL.t("เลขที่อ้างอิงพร้อมเพย์", "PromptPay Ref"), value: transaction.referenceCode, monospaced: true)
                            if let slip = transaction.slipNumber {
                                slipRow(label: FL.t("เลขที่สลิป", "Slip Number"), value: slip, monospaced: true)
                            }
                            if let reason = transaction.refundReason, isRefunded {
                                slipRow(label: FL.t("เหตุผลการคืนเงิน", "Refund Reason"), value: localizedRefundReason(reason))
                            }
                        }

                        Divider()

                        HStack(spacing: 6) {
                            Image(systemName: "lock.shield.fill")
                                .font(.caption2)
                                .foregroundStyle(FoodLoopColors.forest)
                            Text(FL.t(
                                "ใบเสร็จอิเล็กทรอนิกส์ FoodLoop PromptPay (Pre-Rollout Simulation)",
                                "FoodLoop PromptPay Digital E-Slip (Pre-Rollout Simulation)"
                            ))
                                .flScaledFont(size: 10, weight: .medium)
                                .foregroundStyle(FoodLoopColors.inkSecondary)
                        }
                    }
                    .padding(20)
                    .background(FoodLoopColors.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .stroke(PromptPayColors.thaiQRNavy.opacity(0.14), lineWidth: 1.2)
                    )
                    .shadow(color: PromptPayColors.thaiQRNavy.opacity(0.08), radius: 14, y: 6)

                    ShareLink(
                        item: FL.t(
                            "ใบเสร็จ FoodLoop PromptPay\nรายการ: \(transaction.listingTitle) (\(transaction.quantity) ชุด)\nร้าน: \(transaction.providerName)\nยอด: \(THBFormatter.format(satang: transaction.amountSatang))\nอ้างอิง: \(transaction.referenceCode)",
                            "FoodLoop PromptPay E-Slip\nItem: \(FL.listingTitle(transaction.listingTitle)) (\(transaction.quantity) \(transaction.quantity == 1 ? "set" : "sets"))\nStore: \(FL.providerName(transaction.providerName))\nAmount: \(THBFormatter.format(satang: transaction.amountSatang))\nRef: \(transaction.referenceCode)"
                        )
                    ) {
                        HStack(spacing: 8) {
                            Image(systemName: "square.and.arrow.up")
                            Text(FL.t("แชร์ / บันทึกสลิป", "Share / Save E-Slip"))
                                .font(.headline.weight(.bold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(PromptPayColors.thaiQRNavy)
                        .clipShape(Capsule())
                    }
                }
                .padding(16)
            }
            .background(FoodLoopColors.canvas)
            .navigationTitle(FL.t("ใบเสร็จพร้อมเพย์", "PromptPay E-Slip"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(FL.t("ปิด", "Close")) { dismiss() }
                        .fontWeight(.bold)
                }
            }
        }
        .presentationDetents([.large])
    }

    private func slipRow(label: String, value: String, monospaced: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(label)
                .font(.caption)
                .foregroundStyle(FoodLoopColors.inkSecondary)
            Spacer(minLength: 8)
            Text(value)
                .font(monospaced ? .caption.bold().monospaced() : .caption.bold())
                .foregroundStyle(FoodLoopColors.inkPrimary)
                .multilineTextAlignment(.trailing)
        }
    }
}

// MARK: - 3. Seeker PromptPay Payment History Sheet

public struct SeekerPaymentHistorySheet: View {
    @Environment(\.dismiss) private var dismiss
    let seekerUid: String

    @State private var paymentManager = PromptPayPaymentManager.shared
    @State private var selectedReceipt: PromptPayTransaction?

    public init(seekerUid: String) {
        self.seekerUid = seekerUid
    }

    private var history: [PromptPayTransaction] {
        paymentManager.seekerTransactions(uid: seekerUid)
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    // Summary Hero Card
                    HStack(spacing: 12) {
                        summaryMetricBox(
                            title: FL.t("ยอดชำระพร้อมเพย์", "Total PromptPay Paid"),
                            value: THBFormatter.format(satang: paymentManager.seekerTotalPaidSatang(uid: seekerUid)),
                            tint: .white
                        )
                        summaryMetricBox(
                            title: FL.t("ประหยัดไปทั้งหมด", "Total Saved"),
                            value: THBFormatter.format(satang: paymentManager.seekerTotalSavedSatang(uid: seekerUid)),
                            tint: Color(hex: 0x8CF7AE)
                        )
                    }
                    .padding(16)
                    .background(
                        LinearGradient(
                            colors: [PromptPayColors.thaiQRDeep, PromptPayColors.thaiQRNavy, FoodLoopColors.forest],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                    if history.isEmpty {
                        FoodLoopStateView(
                            icon: "qrcode",
                            title: FL.t("ยังไม่มีประวัติการชำระผ่านพร้อมเพย์", "No PromptPay History Yet"),
                            message: FL.t(
                                "เมื่อคุณจองเมนูราคาพิเศษและชำระผ่านพร้อมเพย์ ใบเสร็จอิเล็กทรอนิกส์จะถูกเก็บไว้ที่นี่",
                                "Your PromptPay digital e-slips for discounted surplus meals will appear here."
                            )
                        )
                        .padding(.top, 24)
                    } else {
                        ForEach(history) { tx in
                            Button {
                                FoodLoopHaptics.lightTap()
                                selectedReceipt = tx
                            } label: {
                                transactionRowCard(tx)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(16)
            }
            .background(FoodLoopColors.canvas)
            .navigationTitle(FL.t("ประวัติชำระเงินพร้อมเพย์", "PromptPay History"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(FL.t("ปิด", "Close")) { dismiss() }
                }
            }
            .sheet(item: $selectedReceipt) { tx in
                PromptPayReceiptSheet(transaction: tx)
            }
        }
    }

    private func summaryMetricBox(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white.opacity(0.82))
            Text(value)
                .font(.title3.weight(.heavy).monospacedDigit())
                .foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.white.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func transactionRowCard(_ tx: PromptPayTransaction) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(tx.status == .refunded ? FoodLoopColors.cream : PromptPayColors.thaiQRBlueTint)
                    .frame(width: 42, height: 42)
                Image(systemName: tx.status == .refunded ? "arrow.uturn.backward" : "qrcode")
                    .font(.subheadline.bold())
                    .foregroundStyle(tx.status == .refunded ? FoodLoopColors.accentDeep : PromptPayColors.thaiQRInk)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(FL.listingTitle(tx.listingTitle))
                    .font(.subheadline.bold())
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                    .lineLimit(1)
                Text("\(FL.providerName(tx.providerName)) · \(tx.payerBankName ?? "PromptPay")")
                    .font(.caption2)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                    .lineLimit(1)
                Text(tx.referenceCode)
                    .flScaledFont(size: 10, weight: .semibold, design: .monospaced)
                    .foregroundStyle(FoodLoopColors.mutedInk)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 3) {
                Text(THBFormatter.format(satang: tx.amountSatang))
                    .font(.subheadline.bold().monospacedDigit())
                    .foregroundStyle(tx.status == .refunded ? FoodLoopColors.accentDeep : PromptPayColors.thaiQRInk)
                Text(tx.status == .refunded ? FL.t("คืนเงินแล้ว", "Refunded") : FL.t("ชำระแล้ว", "Paid"))
                    .flScaledFont(size: 10, weight: .bold)
                    .foregroundStyle(tx.status == .refunded ? FoodLoopColors.accentDeep : FoodLoopColors.forest)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(tx.status == .refunded ? FoodLoopColors.cream : FoodLoopColors.mint)
                    .clipShape(Capsule())
            }
        }
        .padding(14)
        .foodLoopCard()
    }
}

// MARK: - 4. Merchant PromptPay Revenue & Settlement Sheet

public struct MerchantPromptPaySettlementSheet: View {
    @Environment(\.dismiss) private var dismiss
    let provider: ProviderProfile
    let reservations: [Reservation]

    @State private var paymentManager = PromptPayPaymentManager.shared
    @State private var selectedReceipt: PromptPayTransaction?
    @State private var editingPromptPay: Bool = false
    @State private var promptPayInput: String = ""

    public init(provider: ProviderProfile, reservations: [Reservation]) {
        self.provider = provider
        self.reservations = reservations
    }

    private var summary: MerchantPromptPaySummary {
        paymentManager.merchantSummary(providerId: provider.id, reservations: reservations)
    }

    private var storeTransactions: [PromptPayTransaction] {
        paymentManager.merchantTransactions(providerId: provider.id)
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Store PromptPay Earnings Hero
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            HStack(spacing: 6) {
                                Image(systemName: "qrcode.viewfinder")
                                    .font(.caption.bold())
                                Text("FOODLOOP PROMPTPAY SETTLEMENT")
                                    .flScaledFont(size: 10.5, weight: .heavy, design: .rounded)
                                    .tracking(0.4)
                            }
                            .foregroundStyle(Color(hex: 0x9AD1FF))
                            Spacer()
                            Text(FL.t("\(summary.paidOrderCount) รายการ", "\(summary.paidOrderCount) \(summary.paidOrderCount == 1 ? "order" : "orders")"))
                                .font(.caption2.bold())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.16))
                                .clipShape(Capsule())
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text(FL.t("ยอดรับชำระพร้อมเพย์สะสม (รับมอบแล้ว)", "Settled PromptPay Revenue (Handed Over)"))
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.82))
                            Text(THBFormatter.format(satang: summary.settledSatang))
                                .flScaledFont(size: 32, weight: .heavy, design: .rounded, monospacedDigit: true)
                                .foregroundStyle(.white)
                        }

                        HStack(spacing: 10) {
                            settlementKpi(title: FL.t("รอรับอาหาร (Escrow)", "Escrow Pending"), value: THBFormatter.format(satang: summary.escrowPendingSatang), accent: Color(hex: 0xFFE066))
                            settlementKpi(title: FL.t("คืนเงินอัตโนมัติ", "Auto-Refunded"), value: THBFormatter.format(satang: summary.refundedSatang), accent: Color(hex: 0xFFAB91))
                        }
                    }
                    .padding(18)
                    .background(
                        LinearGradient(
                            colors: [PromptPayColors.thaiQRDeep, PromptPayColors.thaiQRNavy, FoodLoopColors.forest],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .shadow(color: PromptPayColors.thaiQRNavy.opacity(0.22), radius: 14, y: 6)

                    // Connected Merchant PromptPay Receiving Account Card
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label(FL.t("บัญชีพร้อมเพย์รับโอนของร้าน", "Store PromptPay Account"), systemImage: "building.columns.fill")
                                .font(.subheadline.bold())
                                .foregroundStyle(PromptPayColors.thaiQRInk)
                            Spacer()
                            Button(editingPromptPay ? FL.t("บันทึก", "Save") : FL.t("แก้ไข", "Edit")) {
                                FoodLoopHaptics.lightTap()
                                if editingPromptPay {
                                    paymentManager.updateMerchantPromptPayDisplay(providerId: provider.id, maskedDisplay: promptPayInput)
                                } else {
                                    promptPayInput = summary.promptPayAccountMasked
                                }
                                editingPromptPay.toggle()
                            }
                            .font(.caption.bold())
                            .foregroundStyle(FoodLoopColors.forest)
                        }

                        if editingPromptPay {
                            TextField(FL.t("เช่น 081-XXX-4567 (ชื่อบัญชีร้าน)", "e.g., 081-XXX-4567 (Store Account Name)"), text: $promptPayInput)
                                .font(.subheadline)
                                .padding(10)
                                .background(FoodLoopColors.canvas)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        } else {
                            HStack(spacing: 8) {
                                Image(systemName: "checkmark.seal.fill")
                                    .foregroundStyle(FoodLoopColors.leaf)
                                Text(localizedPromptPayProxy(summary.promptPayAccountMasked))
                                    .font(.caption.bold().monospaced())
                                    .foregroundStyle(FoodLoopColors.inkPrimary)
                            }
                        }

                        Text(FL.t(
                            "ระบบโอนยอดจาก Escrow เข้าบัญชีพร้อมเพย์ร้านค้าอัตโนมัติหลังสแกน QR ส่งมอบอาหารสำเร็จ (T+1)",
                            "Escrow funds settle automatically to your store PromptPay account after QR handover verification (T+1)."
                        ))
                            .font(.caption2)
                            .foregroundStyle(FoodLoopColors.inkSecondary)
                    }
                    .padding(15)
                    .foodLoopCard()

                    // Store PromptPay Ledger
                    VStack(alignment: .leading, spacing: 10) {
                        Text(FL.t("รายการรับชำระผ่านพร้อมเพย์ล่าสุด", "Recent PromptPay Transactions"))
                            .font(.headline)
                            .foregroundStyle(FoodLoopColors.inkPrimary)

                        if storeTransactions.isEmpty {
                            FoodLoopStateView(
                                icon: "qrcode",
                                title: FL.t("ยังไม่มีรายการพร้อมเพย์", "No PromptPay Transactions Yet"),
                                message: FL.t(
                                    "ยอดชำระจากลูกค้าที่จองเมนูราคาพิเศษจะแสดงที่นี่ทันที",
                                    "Customer PromptPay payments for discounted surplus meals will appear here automatically."
                                )
                            )
                        } else {
                            ForEach(storeTransactions) { tx in
                                Button {
                                    FoodLoopHaptics.lightTap()
                                    selectedReceipt = tx
                                } label: {
                                    HStack(spacing: 12) {
                                        ZStack {
                                            Circle()
                                                .fill(tx.status == .refunded ? FoodLoopColors.cream : FoodLoopColors.mint)
                                                .frame(width: 40, height: 40)
                                            Image(systemName: tx.status == .refunded ? "arrow.uturn.backward" : "bahtsign.circle.fill")
                                                .font(.subheadline.bold())
                                                .foregroundStyle(tx.status == .refunded ? FoodLoopColors.accentDeep : FoodLoopColors.forest)
                                        }
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(FL.t(
                                                "\(tx.listingTitle) · \(tx.quantity) ชุด",
                                                "\(FL.listingTitle(tx.listingTitle)) · \(tx.quantity) \(tx.quantity == 1 ? "set" : "sets")"
                                            ))
                                                .font(.subheadline.bold())
                                                .foregroundStyle(FoodLoopColors.inkPrimary)
                                                .lineLimit(1)
                                            Text("\(tx.payerBankName ?? "PromptPay") · \(tx.slipNumber ?? tx.referenceCode)")
                                                .font(.caption2.monospaced())
                                                .foregroundStyle(FoodLoopColors.inkSecondary)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        Text(THBFormatter.format(satang: tx.amountSatang))
                                            .font(.subheadline.bold().monospacedDigit())
                                            .foregroundStyle(tx.status == .refunded ? FoodLoopColors.accentDeep : FoodLoopColors.forest)
                                    }
                                    .padding(13)
                                    .foodLoopCard()
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(FoodLoopColors.canvas)
            .navigationTitle(FL.t("รับชำระพร้อมเพย์ร้านค้า", "Merchant PromptPay"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(FL.t("ปิด", "Close")) { dismiss() }
                }
            }
            .sheet(item: $selectedReceipt) { tx in
                PromptPayReceiptSheet(transaction: tx)
            }
        }
    }

    private func settlementKpi(title: String, value: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.80))
            Text(value)
                .font(.subheadline.weight(.heavy).monospacedDigit())
                .foregroundStyle(accent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.white.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
