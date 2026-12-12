import SwiftUI

// MARK: - Floating GrabFood-Style Same-Store Basket Bar

/// Persistent bottom floating bar shown inside a partner restaurant's menu (or dish detail)
/// whenever the diner has 1+ items queued in that store's multi-item basket.
public struct FloatingStoreBasketBar: View {
    let basket: SameStoreBasketStore
    let onTapViewBasket: () -> Void

    public init(basket: SameStoreBasketStore, onTapViewBasket: @escaping () -> Void) {
        self.basket = basket
        self.onTapViewBasket = onTapViewBasket
    }

    public var body: some View {
        Button {
            FoodLoopHaptics.mediumTap()
            onTapViewBasket()
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.20))
                        .frame(width: 36, height: 36)
                    Image(systemName: "basket.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color(hex: 0xFFE57A))
                }
                .overlay(alignment: .topTrailing) {
                    Text("\(basket.totalItemCount)")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .foregroundStyle(Color(hex: 0x0B3D22))
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 2)
                        .background(Color(hex: 0xFFE57A))
                        .clipShape(Capsule())
                        .offset(x: 6, y: -4)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(
                        FL.t(
                            "ตะกร้าของร้าน · \(basket.totalItemCount) ชุด",
                            "Store Basket · \(basket.totalItemCount) \(basket.totalItemCount == 1 ? "item" : "items")"
                        )
                    )
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                    if basket.totalSavedSatang > 0 {
                        Text(
                            FL.t(
                                "ประหยัดรวม \(THBFormatter.format(satang: basket.totalSavedSatang)) · รับพร้อมกัน 1 รอบ",
                                "Save \(THBFormatter.format(satang: basket.totalSavedSatang)) · Single pickup trip"
                            )
                        )
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color(hex: 0xB8F5CB))
                        .lineLimit(1)
                    } else {
                        Text(FL.t("รับอาหารพร้อมกัน 1 รอบที่หน้าร้าน", "Collect together in one store pickup"))
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(Color.white.opacity(0.86))
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)

                HStack(spacing: 4) {
                    Text(basket.isAllFree ? FL.t("ฟรี ฿0", "Free ฿0") : THBFormatter.format(satang: basket.subtotalSatang))
                        .font(.subheadline.weight(.black).monospacedDigit())
                    Image(systemName: "arrow.right")
                        .font(.caption.weight(.bold))
                }
                .foregroundStyle(Color(hex: 0x0B3D22))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.white)
                .clipShape(Capsule())
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(FoodLoopColors.emeraldSignatureGradient)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: FoodLoopColors.forestDeep.opacity(0.32), radius: 14, y: 6)
        }
        .buttonStyle(TactilePressButtonStyle(pressedScale: 0.97, enableHaptic: false))
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            FL.t(
                "ดูตะกร้าของร้าน \(basket.totalItemCount) ชุด ยอดรวม \(basket.isAllFree ? "ฟรี" : THBFormatter.format(satang: basket.subtotalSatang))",
                "View store basket, \(basket.totalItemCount) items, total \(basket.isAllFree ? "Free" : THBFormatter.format(satang: basket.subtotalSatang))"
            )
        )
    }
}

// MARK: - Same-Store Multi-Item Basket Checkout Sheet

public struct SameStoreBasketCheckoutSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var session: AppSessionViewModel
    @State private var basket = SameStoreBasketStore.shared
    @State private var couponStore = FoodLoopCouponStore.shared
    @State private var paymentManager = PromptPayPaymentManager.shared

    @State private var selectedBank: SimulatedThaiBank = .kPlus
    @State private var isCheckingOut = false
    @State private var errorMessage: String?
    @State private var completedPasses: [PickupPass]?
    @State private var showAuthSheet = false

    let onOpenPrimaryPass: (PickupPass) -> Void

    public init(
        session: AppSessionViewModel,
        onOpenPrimaryPass: @escaping (PickupPass) -> Void
    ) {
        self.session = session
        self.onOpenPrimaryPass = onOpenPrimaryPass
    }

    private var bestBasketCoupon: FoodLoopCoupon? {
        guard let highestPaid = basket.items
            .filter({ $0.listing.priceMode == .discounted && $0.subtotalSatang > 0 })
            .max(by: { $0.subtotalSatang < $1.subtotalSatang })
        else { return nil }
        return couponStore.bestEligibleClaimedCoupon(for: highestPaid.listing, quantity: highestPaid.quantity)
    }

    private var basketCouponDiscountSatang: Int {
        guard let coupon = bestBasketCoupon,
              let highestPaid = basket.items
                .filter({ $0.listing.priceMode == .discounted && $0.subtotalSatang > 0 })
                .max(by: { $0.subtotalSatang < $1.subtotalSatang })
        else { return 0 }
        return couponStore.discountSatang(for: coupon, listing: highestPaid.listing, quantity: highestPaid.quantity)
    }

    private var netTotalSatang: Int {
        max(0, basket.subtotalSatang - basketCouponDiscountSatang)
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                FoodLoopColors.canvas.ignoresSafeArea()

                if let passes = completedPasses, let primary = passes.first {
                    multiItemSuccessView(passes: passes, primary: primary)
                } else if basket.isEmpty {
                    FoodLoopStateView(
                        icon: "basket",
                        title: FL.t("ตะกร้าของร้านยังว่างอยู่", "Your Store Basket Is Empty"),
                        message: FL.t(
                            "เลือกเพิ่มเมนูอร่อยจากร้านเดียวกันได้หลายรายการเพื่อรับพร้อมกันในรอบเดียว",
                            "Add multiple surplus dishes from the same store to collect together in one pickup trip."
                        )
                    )
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            storeBasketHeaderCard

                            VStack(spacing: 10) {
                                ForEach(basket.items) { item in
                                    basketLineRow(item)
                                }
                            }

                            priceBreakdownCard

                            if !basket.isAllFree {
                                promptPayQuickBankCard
                            }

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
                        }
                        .padding(16)
                        .padding(.bottom, 12)
                    }
                    .safeAreaInset(edge: .bottom) {
                        checkoutBottomDock
                    }
                }
            }
            .navigationTitle(FL.t("ตะกร้าของร้าน", "Store Basket"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(FL.t("ปิด", "Close")) { dismiss() }
                        .disabled(isCheckingOut)
                }
                if !basket.isEmpty && completedPasses == nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(FL.t("ล้างตะกร้า", "Clear"), role: .destructive) {
                            FoodLoopHaptics.lightTap()
                            withAnimation(FoodLoopSpring.snappy) {
                                basket.clear()
                            }
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(FoodLoopColors.danger)
                    }
                }
            }
            .sheet(isPresented: $showAuthSheet) {
                AuthSheetView(session: session)
            }
        }
        .presentationDetents([.large])
    }

    private var storeBasketHeaderCard: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(FoodLoopColors.mint)
                    .frame(width: 44, height: 44)
                Image(systemName: "storefront.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(FoodLoopColors.forest)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(FL.providerName(basket.activeProviderName ?? ""))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                    .lineLimit(1)
                if let cutoff = basket.earliestPickupEndAt {
                    Text(
                        FL.t(
                            "\(basket.distinctDishCount) เมนู (\(basket.totalItemCount) ชุด) · รับพร้อมกันก่อน \(BangkokDateFormatter.timeString(cutoff)) น.",
                            "\(basket.distinctDishCount) dishes (\(basket.totalItemCount) items) · Collect by \(FL.timeString(cutoff))"
                        )
                    )
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(FoodLoopColors.forest)
                    .lineLimit(1)
                }
            }
            Spacer()
        }
        .padding(14)
        .foodLoopCard()
    }

    private func basketLineRow(_ item: StoreBasketItem) -> some View {
        HStack(spacing: 12) {
            FoodListingImageView(
                category: item.listing.category,
                imagePath: item.listing.primaryImagePath,
                height: 62
            )
            .frame(width: 64, height: 62)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(FL.listingTitle(item.listing.title))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                    .lineLimit(1)

                HStack(spacing: 5) {
                    Text(
                        item.listing.priceMode == .free
                            ? FL.t("ฟรี ฿0", "Free ฿0")
                            : THBFormatter.format(satang: item.subtotalSatang)
                    )
                    .font(.caption.weight(.heavy).monospacedDigit())
                    .foregroundStyle(item.listing.priceMode == .free ? FoodLoopColors.leaf : FoodLoopColors.forest)

                    if item.savedSatang > 0 {
                        Text(THBFormatter.format(satang: item.originalSubtotalSatang))
                            .font(.caption2)
                            .strikethrough()
                            .foregroundStyle(FoodLoopColors.mutedInk)
                    }
                }
            }

            Spacer(minLength: 4)

            HStack(spacing: 4) {
                Button {
                    FoodLoopHaptics.selectionTick()
                    withAnimation(FoodLoopSpring.snappy) {
                        basket.setQuantity(item.quantity - 1, for: item.listing.id)
                    }
                } label: {
                    Image(systemName: item.quantity <= 1 ? "trash" : "minus")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(item.quantity <= 1 ? FoodLoopColors.danger : FoodLoopColors.inkPrimary)
                        .frame(width: 28, height: 28)
                }

                Text("\(item.quantity)")
                    .font(.caption.weight(.heavy).monospacedDigit())
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                    .contentTransition(.numericText())
                    .frame(minWidth: 18)

                Button {
                    FoodLoopHaptics.selectionTick()
                    withAnimation(FoodLoopSpring.snappy) {
                        basket.setQuantity(item.quantity + 1, for: item.listing.id)
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(item.quantity < item.maxOrderableQuantity ? FoodLoopColors.forest : FoodLoopColors.mutedInk)
                        .frame(width: 28, height: 28)
                }
                .disabled(item.quantity >= item.maxOrderableQuantity)
            }
            .padding(.horizontal, 4)
            .background(Color.adaptive(lightHex: 0xF4F7F5, darkHex: 0x16261D))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(FoodLoopColors.border, lineWidth: 1))
        }
        .padding(11)
        .foodLoopCard()
    }

    private var priceBreakdownCard: some View {
        VStack(spacing: 9) {
            HStack {
                Text(FL.t("รวมอาหาร \(basket.totalItemCount) ชุด", "Subtotal (\(basket.totalItemCount) items)"))
                    .font(.caption)
                    .foregroundStyle(FoodLoopColors.inkSecondary)
                Spacer()
                Text(THBFormatter.format(satang: basket.subtotalSatang))
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(FoodLoopColors.inkPrimary)
            }

            if let coupon = bestBasketCoupon, basketCouponDiscountSatang > 0 {
                HStack {
                    Label(FL.t("คูปอง \(coupon.code)", "Voucher \(coupon.code)"), systemImage: "ticket.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(FoodLoopColors.forest)
                    Spacer()
                    Text("-\(THBFormatter.format(satang: basketCouponDiscountSatang))")
                        .font(.caption.weight(.heavy).monospacedDigit())
                        .foregroundStyle(FoodLoopColors.forest)
                }
            }

            if basket.totalSavedSatang + basketCouponDiscountSatang > 0 {
                HStack {
                    Text(FL.t("ประหยัดรวมทั้งหมด", "Total Saved vs Regular"))
                        .font(.caption)
                        .foregroundStyle(FoodLoopColors.leaf)
                    Spacer()
                    Text(THBFormatter.format(satang: basket.totalSavedSatang + basketCouponDiscountSatang))
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(FoodLoopColors.leaf)
                }
            }

            Divider()

            HStack {
                Text(FL.t("ยอดชำระสุทธิ", "Net Total"))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(FoodLoopColors.inkPrimary)
                Spacer()
                Text(netTotalSatang == 0 ? FL.t("ฟรี ฿0", "Free ฿0") : THBFormatter.format(satang: netTotalSatang))
                    .font(.title3.weight(.heavy).monospacedDigit())
                    .foregroundStyle(netTotalSatang == 0 ? FoodLoopColors.leaf : Color.adaptive(lightHex: 0x113566, darkHex: 0x7CC5FF))
            }
        }
        .padding(15)
        .foodLoopCard()
    }

    private var promptPayQuickBankCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(FL.t("ชำระรวมครั้งเดียวผ่านพร้อมเพย์", "Single PromptPay Escrow Transfer"), systemImage: "qrcode.viewfinder")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.adaptive(lightHex: 0x113566, darkHex: 0x7CC5FF))
                Spacer()
                Text(FL.t("฿0 ค่าธรรมเนียม", "฿0 Fee"))
                    .font(.system(size: 10, weight: .bold))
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
                            }
                            .foregroundStyle(isSelected ? .white : FoodLoopColors.inkPrimary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(isSelected ? Color(hex: bank.accentHex) : FoodLoopColors.canvas)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(isSelected ? Color.clear : FoodLoopColors.border, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(14)
        .foodLoopCard()
    }

    private var checkoutBottomDock: some View {
        VStack(spacing: 8) {
            Button {
                guard session.isSignedIn else {
                    showAuthSheet = true
                    return
                }
                Task { await performBasketCheckout() }
            } label: {
                HStack(spacing: 8) {
                    if isCheckingOut {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: netTotalSatang == 0 ? "checkmark.seal.fill" : "qrcode.viewfinder")
                            .font(.subheadline.weight(.bold))
                        Text(
                            netTotalSatang == 0
                                ? FL.t("ยืนยันจองฟรีรวม \(basket.totalItemCount) ชุด", "Confirm Free Rescue (\(basket.totalItemCount) items)")
                                : FL.t("ชำระพร้อมเพย์ผ่าน \(selectedBank.rawValue) · \(THBFormatter.format(satang: netTotalSatang))", "Pay via \(selectedBank.rawValue) · \(THBFormatter.format(satang: netTotalSatang))")
                        )
                        .font(.subheadline.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                    }
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(
                    LinearGradient(
                        colors: netTotalSatang == 0
                            ? [FoodLoopColors.leaf, FoodLoopColors.forest]
                            : [Color(hex: 0x113566), FoodLoopColors.forest],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .clipShape(Capsule())
                .shimmerSweep()
            }
            .disabled(isCheckingOut || basket.isEmpty || session.isOfflineRestricted)
            .buttonStyle(TactilePressButtonStyle(pressedScale: 0.96, enableHaptic: false))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(FoodLoopColors.surface.opacity(0.97))
        .overlay(alignment: .top) { Divider() }
    }

    private func multiItemSuccessView(passes: [PickupPass], primary: PickupPass) -> some View {
        ScrollView {
            VStack(spacing: 18) {
                ZStack {
                    Circle()
                        .fill(FoodLoopColors.mint)
                        .frame(width: 78, height: 78)
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(FoodLoopColors.leaf)
                }
                .padding(.top, 24)

                VStack(spacing: 6) {
                    Text(FL.t("จองอาหารครบ \(passes.count) เมนูสำเร็จ!", "Reserved All \(passes.count) Dishes!"))
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(FoodLoopColors.inkPrimary)
                    Text(FL.t("รับพร้อมกันได้ที่ \(primary.reservation.providerName)", "Collect together at \(FL.providerName(primary.reservation.providerName))"))
                        .font(.subheadline)
                        .foregroundStyle(FoodLoopColors.inkSecondary)
                }

                VStack(spacing: 10) {
                    ForEach(passes) { pass in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(FL.listingTitle(pass.reservation.listingTitle))
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(FoodLoopColors.inkPrimary)
                                Text(pass.reservation.referenceCode)
                                    .font(.caption.monospaced().bold())
                                    .foregroundStyle(FoodLoopColors.forest)
                            }
                            Spacer()
                            Text(FL.t("×\(pass.reservation.quantity) ชุด", "×\(pass.reservation.quantity)"))
                                .font(.subheadline.weight(.heavy))
                                .foregroundStyle(FoodLoopColors.forest)
                        }
                        .padding(13)
                        .foodLoopCard()
                    }
                }

                FoodLoopPrimaryButton(
                    FL.t("เปิดบัตร QR รับอาหารเลย", "Open Pickup QR Pass"),
                    icon: "qrcode",
                    tone: FoodLoopColors.forest
                ) {
                    dismiss()
                    onOpenPrimaryPass(primary)
                }
                .padding(.top, 6)
            }
            .padding(20)
        }
    }

    private func performBasketCheckout() async {
        isCheckingOut = true
        errorMessage = nil
        let appliedCoupon = bestBasketCoupon
        let discountSatang = basketCouponDiscountSatang
        let snapshotItems = basket.items

        do {
            let passes = try await basket.checkoutAll(
                using: session.dependencies.reserveFoodUseCase,
                couponCode: appliedCoupon?.code
            )
            // Record simulated PromptPay slips for each discounted pass
            for (idx, pass) in passes.enumerated() where pass.reservation.priceMode == .discounted {
                if let matched = snapshotItems.first(where: { $0.listing.id == pass.reservation.listingId }) {
                    let lineDiscount = (idx == 0) ? discountSatang : 0
                    let pending = paymentManager.createPendingCheckout(
                        listing: matched.listing,
                        quantity: matched.quantity,
                        seekerUid: pass.reservation.seekerUid,
                        discountSatang: lineDiscount
                    )
                    _ = paymentManager.confirmSimulatedPayment(
                        transactionId: pending.id,
                        bank: selectedBank,
                        reservation: pass.reservation
                    )
                }
            }
            if let appliedCoupon, discountSatang > 0 {
                couponStore.markRedeemed(id: appliedCoupon.id)
            }
            if let primary = passes.first {
                await PickupNotificationManager.shared.schedulePickupReminders(for: primary.reservation)
                await PickupLiveActivityManager.shared.startOrUpdate(
                    for: primary.reservation,
                    stage: .orderReceived,
                    etaMinutes: nil
                )
            }
            FoodLoopHaptics.successBurst()
            withAnimation(FoodLoopSpring.bouncy) {
                completedPasses = passes
            }
        } catch {
            FoodLoopHaptics.errorBuzz()
            errorMessage = FirebaseBootstrap.mapError(error).localizedDescription
        }
        isCheckingOut = false
    }
}
