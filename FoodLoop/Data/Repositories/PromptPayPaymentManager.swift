import Foundation
import Observation

/// `@MainActor` pre-rollout PromptPay QR payment manager coordinating dynamic EMVCo QR creation,
/// simulated Thai mobile-banking verification, digital e-slips, eligible pre-window auto-refunds,
/// seeker savings tracking, and merchant PromptPay settlement summaries.
@MainActor
@Observable
public final class PromptPayPaymentManager {
    public static let shared = PromptPayPaymentManager(seedPilotTransactions: true, defaults: .standard)

    public private(set) var transactions: [PromptPayTransaction] = []
    public private(set) var merchantPromptPayMaskedByProvider: [String: String] = [
        "prov_kruajaidee": "0-1055-XXXXX-88-2 (Krua Jai Dee Co., Ltd.)",
        "prov_aroi_siam": "0-1055-XXXXX-41-9 (Siam Tasty Kitchen)",
        "prov_samyan_bake": "0-1055-XXXXX-52-7 (Samyan ButterBake)"
    ]
    /// Per-merchant PromptPay Tax ID / e-Wallet proxy registry (never hardcoded to a single store).
    public private(set) var merchantPromptPayProxyByProvider: [String: String] = [
        "prov_kruajaidee": "0105569012882",
        "prov_aroi_siam": "0105569012419",
        "prov_samyan_bake": "0105569012527"
    ]

    /// Resolves the merchant-specific PromptPay proxy ID (or derives a deterministic partner clearing ID).
    public func proxyId(for providerId: String) -> String {
        if let configured = merchantPromptPayProxyByProvider[providerId], !configured.isEmpty {
            return configured
        }
        // Deterministic 13-digit PromptPay merchant clearing ID scoped to providerId
        var hash: UInt64 = 5381
        for byte in providerId.utf8 {
            hash = ((hash &<< 5) &+ hash) &+ UInt64(byte)
        }
        let suffix = String(format: "%06llu", hash % 1_000_000)
        return "0105569\(suffix)"
    }

    public func registerMerchantPromptPayProxy(providerId: String, proxyId: String, maskedDisplay: String? = nil) {
        let digits = proxyId.filter(\.isNumber)
        guard digits.count >= 10, digits.count <= 15 else { return }
        merchantPromptPayProxyByProvider[providerId] = digits
        if let maskedDisplay, !maskedDisplay.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            merchantPromptPayMaskedByProvider[providerId] = maskedDisplay.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    private var sequenceCounter: Int = 4100
    private let defaults: UserDefaults?
    private let storageKey = "com.foodloop.promptpay.transactions.v1"

    public init(seedPilotTransactions: Bool = false, defaults: UserDefaults? = nil) {
        self.defaults = defaults
        if seedPilotTransactions {
            seedInitialTransactions()
        }
        loadPersistedTransactions()
    }

    // MARK: - Checkout & Confirmation

    private static let referenceDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.calendar = Calendar(identifier: .gregorian)
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = TimeZone(identifier: "Asia/Bangkok") ?? .current
        df.dateFormat = "yyyyMMdd"
        return df
    }()

    /// Generates a dynamic Bangkok-date PromptPay reference code (`PPyyyyMMdd-XXXX`).
    public static func makeReferenceCode(date: Date, sequence: Int) -> String {
        "PP\(referenceDateFormatter.string(from: date))-\(String(format: "%04d", max(1, sequence)))"
    }

    /// Creates a new 15-minute dynamic PromptPay QR checkout transaction with exact integer satang pricing.
    public func createPendingCheckout(
        listing: FoodListing,
        quantity: Int,
        seekerUid: String,
        discountSatang: Int = 0,
        now: Date = Date()
    ) -> PromptPayTransaction {
        sequenceCounter += 1
        let baseSatang = max(0, listing.offerPriceSatang * quantity)
        let appliedDiscount = max(0, min(discountSatang, max(0, baseSatang - FoodLoopCouponStore.minimumPayableFloorSatang)))
        let amountSatang = max(0, baseSatang - appliedDiscount)
        let originalSatang = listing.originalPriceSatang.map { $0 * quantity } ?? (appliedDiscount > 0 ? baseSatang : nil)
        let ref = Self.makeReferenceCode(date: now, sequence: sequenceCounter)
        let emv = PromptPayQRBuilder.buildPayload(
            proxyId: proxyId(for: listing.providerId),
            amountSatang: amountSatang,
            reference: ref
        )
        let proxyMasked = merchantPromptPayMaskedByProvider[listing.providerId] ?? "0-1055-XXXXX-88-2"

        let tx = PromptPayTransaction(
            id: "tx_\(UUID().uuidString.prefix(10).lowercased())",
            referenceCode: ref,
            slipNumber: nil,
            reservationId: nil,
            reservationReferenceCode: nil,
            listingId: listing.id,
            listingTitle: listing.title,
            providerId: listing.providerId,
            providerName: listing.providerName,
            seekerUid: seekerUid,
            quantity: quantity,
            amountSatang: amountSatang,
            originalAmountSatang: originalSatang,
            paymentMethod: .promptPayQR,
            status: .pending,
            promptPayProxyMasked: proxyMasked,
            payerBankName: nil,
            emvPayload: emv,
            createdAt: now,
            expiresAt: now.addingTimeInterval(15 * 60),
            paidAt: nil,
            refundedAt: nil,
            refundReason: nil
        )
        transactions.insert(tx, at: 0)
        persistTransactions()
        return tx
    }

    /// Updates a pending checkout's payable amount & regenerates its EMVCo PromptPay QR payload
    /// whenever the user applies or removes a FoodLoop discount coupon before paying.
    @discardableResult
    public func updatePendingCheckoutAmount(
        _ transactionId: String,
        amountSatang: Int
    ) -> PromptPayTransaction? {
        guard let idx = transactions.firstIndex(where: { $0.id == transactionId && $0.status == .pending }) else {
            return nil
        }
        var tx = transactions[idx]
        let clamped = max(0, amountSatang)
        tx.amountSatang = clamped
        tx.emvPayload = PromptPayQRBuilder.buildPayload(
            proxyId: proxyId(for: tx.providerId),
            amountSatang: clamped,
            reference: tx.referenceCode
        )
        transactions[idx] = tx
        persistTransactions()
        return tx
    }

    /// Refreshes an expired pending PromptPay QR with a fresh 15-minute expiry and live Bangkok-date reference.
    public func refreshPendingCheckout(_ transactionId: String, now: Date = Date()) -> PromptPayTransaction? {
        guard let idx = transactions.firstIndex(where: { $0.id == transactionId }) else { return nil }
        sequenceCounter += 1
        let newRef = Self.makeReferenceCode(date: now, sequence: sequenceCounter)
        var tx = transactions[idx]
        tx.referenceCode = newRef
        tx.status = .pending
        tx.expiresAt = now.addingTimeInterval(15 * 60)
        tx.emvPayload = PromptPayQRBuilder.buildPayload(
            proxyId: proxyId(for: tx.providerId),
            amountSatang: tx.amountSatang,
            reference: newRef
        )
        transactions[idx] = tx
        persistTransactions()
        return tx
    }

    /// Marks a pending PromptPay transaction as PAID after simulated bank verification and links it to the confirmed reservation.
    @discardableResult
    public func confirmSimulatedPayment(
        transactionId: String,
        bank: SimulatedThaiBank,
        reservation: Reservation,
        now: Date = Date()
    ) -> PromptPayTransaction? {
        guard let idx = transactions.firstIndex(where: { $0.id == transactionId }) else { return nil }
        var tx = transactions[idx]
        tx.status = .paid
        tx.payerBankName = bank.rawValue
        tx.reservationId = reservation.id
        tx.reservationReferenceCode = reservation.referenceCode
        tx.paidAt = now
        tx.slipNumber = "SLIP-\(bank.shortCode)-\(String(tx.referenceCode.suffix(4)))"
        transactions[idx] = tx
        persistTransactions()
        return tx
    }

    /// Automatically refunds a paid PromptPay transaction when a seeker cancels before the pickup start window.
    @discardableResult
    public func processAutoRefund(
        forReservationId reservationId: String,
        reason: String,
        now: Date = Date()
    ) -> PromptPayTransaction? {
        guard let idx = transactions.firstIndex(where: { $0.reservationId == reservationId && $0.status == .paid }) else {
            return nil
        }
        var tx = transactions[idx]
        tx.status = .refunded
        tx.refundedAt = now
        tx.refundReason = reason
        transactions[idx] = tx
        persistTransactions()
        return tx
    }

    private func loadPersistedTransactions() {
        guard let defaults,
              let data = defaults.data(forKey: storageKey)
        else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let saved = try? decoder.decode([PromptPayTransaction].self, from: data) else { return }
        let existingIds = Set(transactions.map(\.id))
        let merged = saved.filter { !existingIds.contains($0.id) }
        if !merged.isEmpty {
            transactions = merged + transactions
            sequenceCounter = max(sequenceCounter, 4100 + transactions.count)
        }
    }

    private func persistTransactions() {
        guard let defaults else { return }
        let userOwned = transactions.filter { !$0.id.hasPrefix("tx_seed_") }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(userOwned) else { return }
        defaults.set(data, forKey: storageKey)
    }

    // MARK: - Queries & Summaries

    public func transaction(forReservationId reservationId: String) -> PromptPayTransaction? {
        transactions.first(where: { $0.reservationId == reservationId })
    }

    public func seekerTransactions(uid: String) -> [PromptPayTransaction] {
        transactions
            .filter { $0.seekerUid == uid && ($0.status == .paid || $0.status == .refunded) }
            .sorted { ($0.paidAt ?? $0.createdAt) > ($1.paidAt ?? $1.createdAt) }
    }

    public func seekerTotalPaidSatang(uid: String) -> Int {
        seekerTransactions(uid: uid)
            .filter { $0.status == .paid }
            .reduce(0) { $0 + $1.amountSatang }
    }

    public func seekerTotalSavedSatang(uid: String) -> Int {
        seekerTransactions(uid: uid)
            .filter { $0.status == .paid }
            .reduce(0) { $0 + $1.savedSatang }
    }

    public func merchantTransactions(providerId: String) -> [PromptPayTransaction] {
        transactions
            .filter { $0.providerId == providerId && ($0.status == .paid || $0.status == .refunded) }
            .sorted { ($0.paidAt ?? $0.createdAt) > ($1.paidAt ?? $1.createdAt) }
    }

    public func merchantSummary(
        providerId: String,
        reservations: [Reservation]
    ) -> MerchantPromptPaySummary {
        let storeTx = merchantTransactions(providerId: providerId)
        let resMap = Dictionary(uniqueKeysWithValues: reservations.map { ($0.id, $0) })

        var settled = 0
        var escrow = 0
        var refunded = 0
        var paidCount = 0

        for tx in storeTx {
            switch tx.status {
            case .paid:
                paidCount += 1
                if let resId = tx.reservationId, let res = resMap[resId] {
                    if res.status == .pickedUp {
                        settled += tx.amountSatang
                    } else if res.status == .confirmed {
                        escrow += tx.amountSatang
                    }
                } else {
                    // Historical seeded settled transaction
                    settled += tx.amountSatang
                }
            case .refunded:
                refunded += tx.amountSatang
            case .pending, .notRequired, .expired:
                break
            }
        }

        let account = merchantPromptPayMaskedByProvider[providerId] ?? "0-1055-XXXXX-88-2 (FoodLoop Partner)"
        return MerchantPromptPaySummary(
            settledSatang: settled,
            escrowPendingSatang: escrow,
            refundedSatang: refunded,
            paidOrderCount: paidCount,
            promptPayAccountMasked: account
        )
    }

    public func updateMerchantPromptPayDisplay(providerId: String, maskedDisplay: String) {
        let trimmed = maskedDisplay.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        merchantPromptPayMaskedByProvider[providerId] = trimmed
    }

    // MARK: - Seed Realistic Pilot PromptPay History

    private func seedInitialTransactions() {
        let now = Date()
        let pastRef = "PP20261122-0018"
        let pastTx = PromptPayTransaction(
            id: "tx_seed_past_002",
            referenceCode: pastRef,
            slipNumber: "SLIP-KBANK-0018",
            reservationId: "res_demo_002",
            reservationReferenceCode: "#FL20261122-0018",
            listingId: "list_khaomangai",
            listingTitle: "Hainanese Chicken Rice (Today's Surplus)",
            providerId: "prov_aroi_siam",
            providerName: "Siam Tasty Kitchen",
            seekerUid: "demo_seeker_1",
            quantity: 1,
            amountSatang: 4500,
            originalAmountSatang: 6500,
            paymentMethod: .promptPayQR,
            status: .paid,
            promptPayProxyMasked: "0-1055-XXXXX-41-9",
            payerBankName: SimulatedThaiBank.kPlus.rawValue,
            emvPayload: PromptPayQRBuilder.buildPayload(amountSatang: 4500, reference: pastRef),
            createdAt: now.addingTimeInterval(-88_000),
            expiresAt: now.addingTimeInterval(-87_100),
            paidAt: now.addingTimeInterval(-87_920)
        )

        let storeRef1 = "PP20261123-0102"
        let storeTx1 = PromptPayTransaction(
            id: "tx_seed_merchant_01",
            referenceCode: storeRef1,
            slipNumber: "SLIP-SCB-0102",
            reservationId: "res_hist_m01",
            reservationReferenceCode: "#FL20261123-0021",
            listingId: "list_krapow",
            listingTitle: "Basil Stir-Fry Chicken & Fried Egg",
            providerId: "prov_kruajaidee",
            providerName: "Krua Jai Dee Kitchen (Bangkok)",
            seekerUid: "demo_customer_bkk_01",
            quantity: 2,
            amountSatang: 7800,
            originalAmountSatang: 12000,
            paymentMethod: .promptPayQR,
            status: .paid,
            promptPayProxyMasked: "0-1055-XXXXX-88-2",
            payerBankName: SimulatedThaiBank.scbEasy.rawValue,
            emvPayload: PromptPayQRBuilder.buildPayload(amountSatang: 7800, reference: storeRef1),
            createdAt: now.addingTimeInterval(-14_400),
            expiresAt: now.addingTimeInterval(-13_500),
            paidAt: now.addingTimeInterval(-14_310)
        )

        let storeRef2 = "PP20261123-0109"
        let storeTx2 = PromptPayTransaction(
            id: "tx_seed_merchant_02",
            referenceCode: storeRef2,
            slipNumber: "SLIP-KTB-0109",
            reservationId: "res_hist_m02",
            reservationReferenceCode: "#FL20261123-0029",
            listingId: "list_krapow",
            listingTitle: "Basil Stir-Fry Chicken & Fried Egg",
            providerId: "prov_kruajaidee",
            providerName: "Krua Jai Dee Kitchen (Bangkok)",
            seekerUid: "demo_customer_bkk_02",
            quantity: 1,
            amountSatang: 3900,
            originalAmountSatang: 6000,
            paymentMethod: .promptPayQR,
            status: .paid,
            promptPayProxyMasked: "0-1055-XXXXX-88-2",
            payerBankName: SimulatedThaiBank.krungthaiNext.rawValue,
            emvPayload: PromptPayQRBuilder.buildPayload(amountSatang: 3900, reference: storeRef2),
            createdAt: now.addingTimeInterval(-7_200),
            expiresAt: now.addingTimeInterval(-6_300),
            paidAt: now.addingTimeInterval(-7_140)
        )

        transactions = [storeTx2, storeTx1, pastTx]
    }
}
