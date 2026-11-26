import Foundation
import NaturalLanguage

// MARK: - 1. Smart "Leave Now" & Proactive No-Show Risk Model

public enum PickupTimingUrgency: String, Equatable, Hashable, Sendable {
    case onTrack
    case leaveNow
    case atRisk
    case missedWindow
    case completed
}

public struct SmartLeaveNowPlan: Equatable, Hashable, Sendable {
    public let urgency: PickupTimingUrgency
    public let travelMinutes: Int
    public let isWalking: Bool
    public let estimatedPrepMinutesRemaining: Int
    public let estimatedReadyAt: Date
    public let optimalLeaveAt: Date
    public let latestSafeLeaveAt: Date
    public let minutesUntilOptimalLeave: Int
    public let minutesUntilCutoff: Int
    public let slackMinutes: Int
    public let leaveNowAlertDate: Date?
    public let proactiveLateCheckAlertDate: Date?

    public var isAtRiskOfMissing: Bool {
        urgency == .atRisk || urgency == .missedWindow
    }

    public var shouldShowReleasePrompt: Bool {
        urgency == .atRisk || urgency == .missedWindow || (urgency == .leaveNow && minutesUntilCutoff <= 25)
    }

    public var travelSymbolName: String {
        isWalking ? "figure.walk" : "scooter"
    }

    @MainActor
    public var headlineText: String {
        let leaveTime = FL.timeString(optimalLeaveAt)
        switch urgency {
        case .onTrack:
            return FL.t(
                "ควรออกเดินทางเวลา \(leaveTime) น.",
                "Best time to leave: \(leaveTime)"
            )
        case .leaveNow:
            return FL.t(
                "ออกเดินทางตอนนี้เลย · ถึงพอดีพร้อมรับ",
                "Leave now to arrive right on time"
            )
        case .atRisk:
            return FL.t(
                "เสี่ยงมาไม่ทันรอบรับ (เหลืออีก \(max(1, minutesUntilCutoff)) นาที)",
                "Tight window — \(max(1, minutesUntilCutoff)) min left before cutoff"
            )
        case .missedWindow:
            return FL.t(
                "เลยเวลารับอาหารแล้ว — ปล่อยสิทธิ์คืนให้ระบบได้",
                "Pickup window passed — you can release this order"
            )
        case .completed:
            return FL.t("รับอาหารเรียบร้อยแล้ว", "Meal collected")
        }
    }

    @MainActor
    public var subtitleText: String {
        let modeText = isWalking
            ? FL.t("เดิน ~\(travelMinutes) นาที", "~\(travelMinutes) min walk")
            : FL.t("เดินทาง ~\(travelMinutes) นาที", "~\(travelMinutes) min ride")
        let cutoff = FL.timeString(estimatedReadyAt)
        switch urgency {
        case .onTrack:
            if estimatedPrepMinutesRemaining > 0 {
                return FL.t(
                    "\(modeText) · คาดว่าพร้อมรับเวลา \(cutoff) น. (อีก ~\(max(1, minutesUntilOptimalLeave)) นาทีค่อยออก)",
                    "\(modeText) · Estimated ready at \(cutoff) (leave in ~\(max(1, minutesUntilOptimalLeave)) min)"
                )
            }
            return FL.t(
                "\(modeText) · เผื่อเวลาเดินรับที่เคาน์เตอร์ 5 นาที",
                "\(modeText) · Includes 5-min counter check-in buffer"
            )
        case .leaveNow:
            return FL.t(
                "\(modeText) · ออกตอนนี้จะถึงหน้าร้านทันก่อนหมดเวลาอย่างสบาย",
                "\(modeText) · Departing now gives you a comfortable buffer"
            )
        case .atRisk:
            return FL.t(
                "ใช้เวลา\(modeText) · หากมาไม่ทัน ปล่อยสิทธิ์ให้คนใกล้ร้านรับแทนได้",
                "Needs \(modeText) · Running late? Release so a neighbor can rescue it"
            )
        case .missedWindow:
            return FL.t(
                "ปล่อยสิทธิ์เพื่ออัปเดตสถานะร้านและลดโอกาสอาหารเหลือทิ้ง",
                "Release this booking to notify the store and keep food rescue accurate"
            )
        case .completed:
            return FL.t(
                "ดูคำแนะนำการเก็บรักษาและอุ่นทานด้านล่าง",
                "See tailored storage & reheating guidance below"
            )
        }
    }
}

// MARK: - 2. Individual Dish Storage & Reheating Guide Model

public enum DishCareArchetype: String, Equatable, Hashable, Sendable {
    case chilledCreamCake
    case flakyBakery
    case mangoStickyRice
    case hotThaiRiceMeal
    case wokNoodles
    case icedBeverage
    case freshSaladOrToast
    case freshCutFruit
    case sandwichOrWrap
    case frozenPack
    case surpriseBox
    case generalMeal
}

public struct DishStorageAndReheatGuide: Equatable, Hashable, Sendable {
    public let archetype: DishCareArchetype
    public let dishCategoryBadgeTh: String
    public let dishCategoryBadgeEn: String
    public let consumeWithinTh: String
    public let consumeWithinEn: String
    public let storageInstructionTh: String
    public let storageInstructionEn: String
    public let reheatInstructionTh: String
    public let reheatInstructionEn: String
    public let reheatBadgeTh: String
    public let reheatBadgeEn: String
    public let needsReheating: Bool
    public let safetyNoteTh: String?
    public let safetyNoteEn: String?

    @MainActor
    public var categoryBadge: String {
        FL.t(dishCategoryBadgeTh, dishCategoryBadgeEn)
    }

    @MainActor
    public var consumeWithinText: String {
        FL.t(consumeWithinTh, consumeWithinEn)
    }

    @MainActor
    public var storageInstruction: String {
        FL.t(storageInstructionTh, storageInstructionEn)
    }

    @MainActor
    public var reheatInstruction: String {
        FL.t(reheatInstructionTh, reheatInstructionEn)
    }

    @MainActor
    public var reheatBadge: String {
        FL.t(reheatBadgeTh, reheatBadgeEn)
    }

    @MainActor
    public var safetyNote: String? {
        guard let th = safetyNoteTh, let en = safetyNoteEn else { return nil }
        return FL.t(th, en)
    }

    public func readAloudScript(dishTitle: String, isEnglish: Bool) -> String {
        if isEnglish {
            let note = safetyNoteEn.map { " \($0)" } ?? ""
            return "Care guide for \(dishTitle). \(consumeWithinEn). Storage: \(storageInstructionEn). Serving: \(reheatInstructionEn).\(note)"
        }
        let note = safetyNoteTh.map { " \($0)" } ?? ""
        return "คำแนะนำการเก็บรักษาสำหรับ \(dishTitle) ควร\(consumeWithinTh) การเก็บรักษา: \(storageInstructionTh) วิธีทานและอุ่น: \(reheatInstructionTh)\(note)"
    }
}

// MARK: - 3. On-Device Smart Pickup Assistant Engine (Zero-PII, Offline-First, Food-Safety Sound)

public enum SmartPickupAssistantEngine {
    /// Calculates the optimal departure time, live prep-to-arrival alignment, and late-risk / no-show status.
    public static func makeLeaveNowPlan(
        reservation: Reservation,
        stage: FoodPreparationStage,
        travelEstimate: PickupTravelEstimate?,
        now: Date = Date()
    ) -> SmartLeaveNowPlan {
        let travelMinutes = travelEstimate.map {
            $0.prefersWalking ? $0.walkingMinutes : $0.drivingMinutes
        } ?? 8
        let isWalking = travelEstimate?.prefersWalking ?? true

        if stage == .handedOver || reservation.status == .pickedUp {
            return SmartLeaveNowPlan(
                urgency: .completed,
                travelMinutes: travelMinutes,
                isWalking: isWalking,
                estimatedPrepMinutesRemaining: 0,
                estimatedReadyAt: now,
                optimalLeaveAt: now,
                latestSafeLeaveAt: reservation.pickupEndAt,
                minutesUntilOptimalLeave: 0,
                minutesUntilCutoff: 0,
                slackMinutes: 0,
                leaveNowAlertDate: nil,
                proactiveLateCheckAlertDate: nil
            )
        }

        let prepRemaining: Int
        switch stage {
        case .orderReceived: prepRemaining = 12
        case .preparingInKitchen: prepRemaining = 7
        case .safetyCheckedAndPacked: prepRemaining = 3
        case .readyAtCounter, .handedOver: prepRemaining = 0
        }

        let counterBufferMinutes = 5
        let minutesUntilCutoff = Int(floor(reservation.pickupEndAt.timeIntervalSince(now) / 60.0))
        let slackMinutes = minutesUntilCutoff - (travelMinutes + counterBufferMinutes)

        let projectedReady = now.addingTimeInterval(Double(prepRemaining) * 60)
        let estimatedReadyAt = min(
            max(reservation.pickupStartAt, projectedReady),
            reservation.pickupEndAt
        )

        let latestSafeLeaveAt = reservation.pickupEndAt.addingTimeInterval(
            -Double(travelMinutes + counterBufferMinutes) * 60
        )
        let idealLeaveForFreshPickup = estimatedReadyAt.addingTimeInterval(-Double(travelMinutes) * 60)
        let optimalLeaveAt = min(idealLeaveForFreshPickup, latestSafeLeaveAt)
        let minutesUntilOptimalLeave = Int(ceil(optimalLeaveAt.timeIntervalSince(now) / 60.0))

        let urgency: PickupTimingUrgency
        if minutesUntilCutoff <= 0 {
            urgency = .missedWindow
        } else if slackMinutes <= 10 {
            urgency = .atRisk
        } else if minutesUntilOptimalLeave <= 3 || stage == .readyAtCounter {
            urgency = .leaveNow
        } else {
            urgency = .onTrack
        }

        let leaveNowAlertDate: Date? = optimalLeaveAt.timeIntervalSince(now) > 30 ? optimalLeaveAt : nil
        let lateCheckLeadSeconds = Double(max(15, travelMinutes + 10)) * 60
        let rawLateCheckDate = reservation.pickupEndAt.addingTimeInterval(-lateCheckLeadSeconds)
        let proactiveLateCheckAlertDate: Date? = rawLateCheckDate.timeIntervalSince(now) > 30 ? rawLateCheckDate : nil

        return SmartLeaveNowPlan(
            urgency: urgency,
            travelMinutes: travelMinutes,
            isWalking: isWalking,
            estimatedPrepMinutesRemaining: prepRemaining,
            estimatedReadyAt: estimatedReadyAt,
            optimalLeaveAt: optimalLeaveAt,
            latestSafeLeaveAt: latestSafeLeaveAt,
            minutesUntilOptimalLeave: minutesUntilOptimalLeave,
            minutesUntilCutoff: minutesUntilCutoff,
            slackMinutes: slackMinutes,
            leaveNowAlertDate: leaveNowAlertDate,
            proactiveLateCheckAlertDate: proactiveLateCheckAlertDate
        )
    }

    /// Generates dish-specific post-pickup storage and reheating instructions using NaturalLanguage normalization,
    /// storage method, preparation timestamp, and T-12 allergen safety guardrails.
    public static func makeDishCareGuide(
        listingTitle: String,
        category: FoodCategory,
        storageMethod: StorageMethod,
        preparedAt: Date? = nil,
        allergenUnknown: Bool = false
    ) -> DishStorageAndReheatGuide {
        let normalized = normalizeDishTokens(listingTitle)

        let safetyNoteTh: String? = allergenUnknown
            ? "หมายเหตุความปลอดภัย: ร้านไม่ได้ระบุสารก่อภูมิแพ้ครบถ้วน โปรดตรวจฉลากก่อนบริโภค"
            : nil
        let safetyNoteEn: String? = allergenUnknown
            ? "Safety note: Allergens weren't fully declared — verify ingredients before eating."
            : nil

        // 1. Frozen packs always obey cold-chain rules first
        if storageMethod == .frozen {
            return DishStorageAndReheatGuide(
                archetype: .frozenPack,
                dishCategoryBadgeTh: "อาหารแช่แข็ง",
                dishCategoryBadgeEn: "Frozen Food",
                consumeWithinTh: "เก็บช่องฟรีซได้ 3–5 วัน",
                consumeWithinEn: "Keep frozen 3–5 days",
                storageInstructionTh: "นำเข้าช่องแช่แข็ง (-18°C) ทันทีเมื่อถึงบ้าน และย้ายมาช่องแช่เย็นค้างคืนก่อนอุ่น",
                storageInstructionEn: "Freeze at -18°C on arrival; thaw overnight in the fridge before heating.",
                reheatInstructionTh: "อุ่นให้ร้อนทั่วถึงเกิน 74°C ด้วยไมโครเวฟหรือหม้อนึ่ง (ไม่ควรนำกลับไปแช่แข็งซ้ำ)",
                reheatInstructionEn: "Heat thoroughly past 74°C in microwave or steamer (do not refreeze).",
                reheatBadgeTh: "อุ่นร้อน > 74°C",
                reheatBadgeEn: "Heat > 74°C",
                needsReheating: true,
                safetyNoteTh: safetyNoteTh,
                safetyNoteEn: safetyNoteEn
            )
        }

        // 2. Surprise / Mystery Bags
        if containsAny(normalized, ["ถุงสุ่ม", "กล่องสุ่ม", "surprise", "mystery"]) || category == .mixedBox {
            return DishStorageAndReheatGuide(
                archetype: .surpriseBox,
                dishCategoryBadgeTh: "กล่องสุ่มอาหารส่วนเกิน",
                dishCategoryBadgeEn: "Surplus Surprise Box",
                consumeWithinTh: "แยกเก็บทันที · ทานภายใน 12–24 ชม.",
                consumeWithinEn: "Sort on arrival · Enjoy in 12–24 hrs",
                storageInstructionTh: "แยกของเย็น/ครีมสดเข้าตู้เย็น (≤ 4°C) ภายใน 2 ชม. ส่วนขนมปังอบเก็บในกล่องปิดสนิทที่อุณหภูมิห้อง",
                storageInstructionEn: "Refrigerate chilled/cream items (≤ 4°C) within 2 hrs; store baked bread airtight at room temp.",
                reheatInstructionTh: "อุ่นเฉพาะเมนูอาหารคาวให้ร้อนจัด ส่วนเบเกอรี่กรอบแนะนำหม้อทอดไร้น้ำมัน 160°C 3 นาที",
                reheatInstructionEn: "Reheat savory meals until steaming; crisp dry pastries in an air fryer at 160°C for 3 min.",
                reheatBadgeTh: "แยกเก็บตามประเภท",
                reheatBadgeEn: "Sort & Reheat Safely",
                needsReheating: true,
                safetyNoteTh: safetyNoteTh,
                safetyNoteEn: safetyNoteEn
            )
        }

        // 3. Chilled Cream Cakes & Japanese Shortcake
        if containsAny(normalized, ["ชอร์ตเค้ก", "เค้ก", "ครีมสด", "มูส", "ชีสเค้ก", "shortcake", "cake", "tiramisu", "mousse", "patisserie"]) {
            return DishStorageAndReheatGuide(
                archetype: .chilledCreamCake,
                dishCategoryBadgeTh: "เบเกอรี่ครีมสดแช่เย็น",
                dishCategoryBadgeEn: "Chilled Cream Pastry",
                consumeWithinTh: "ทานภายใน 4–6 ชม. เพื่อรสชาติที่ดีที่สุด",
                consumeWithinEn: "Best within 4–6 hrs",
                storageInstructionTh: "นำเข้าตู้เย็นช่องธรรมดา (≤ 4°C) ภายใน 45 นาที และปิดกล่องสนิทเพื่อไม่ให้ครีมแห้งหรือดูดกลิ่น",
                storageInstructionEn: "Refrigerate (≤ 4°C) within 45 min in its closed box to keep cream fresh and moist.",
                reheatInstructionTh: "ทานเย็นได้ทันที ไม่ควรนำเข้าไมโครเวฟเพราะครีมสดจะละลายแยกชั้น",
                reheatInstructionEn: "Serve chilled straight from the fridge — do not microwave or fresh cream will melt.",
                reheatBadgeTh: "ทานเย็น · ไม่ต้องอุ่น",
                reheatBadgeEn: "Serve Chilled",
                needsReheating: false,
                safetyNoteTh: safetyNoteTh,
                safetyNoteEn: safetyNoteEn
            )
        }

        // 4. Mango Sticky Rice & Coconut Thai Desserts
        if containsAny(normalized, ["ข้าวเหนียวมะม่วง", "mango", "sticky rice", "กะทิ"]) {
            return DishStorageAndReheatGuide(
                archetype: .mangoStickyRice,
                dishCategoryBadgeTh: "ของหวานไทยกะทิสด",
                dishCategoryBadgeEn: "Fresh Coconut Dessert",
                consumeWithinTh: "ควรทานภายใน 3–4 ชม.",
                consumeWithinEn: "Enjoy within 3–4 hrs",
                storageInstructionTh: "แยกกะทิและมะม่วงแช่เย็น (≤ 4°C) ทันทีเพราะกะทิสดเสียง่าย ส่วนข้าวเหนียวเก็บในกล่องปิดสนิท",
                storageInstructionEn: "Chill mango & coconut sauce (≤ 4°C) right away since fresh coconut cream spoils fast.",
                reheatInstructionTh: "อุ่นเฉพาะข้าวเหนียว 20–30 วินาทีให้นุ่ม แล้วค่อยราดกะทิและวางมะม่วงเย็นด้านบน",
                reheatInstructionEn: "Warm sticky rice alone for 20–30 sec until soft, then top with chilled mango & coconut cream.",
                reheatBadgeTh: "อุ่นเฉพาะข้าว 25 วิ",
                reheatBadgeEn: "Warm Rice 25s Only",
                needsReheating: true,
                safetyNoteTh: safetyNoteTh,
                safetyNoteEn: safetyNoteEn
            )
        }

        // 5. Croissants, Pastries & Artisan Bakery
        if containsAny(normalized, ["ครัวซองต์", "เบเกอรี่", "ขนมปัง", "ซาวร์โดว", "croissant", "bakery", "pastry", "brioche", "danish"]) {
            return DishStorageAndReheatGuide(
                archetype: .flakyBakery,
                dishCategoryBadgeTh: "เบเกอรี่อบสด",
                dishCategoryBadgeEn: "Artisan Baked Goods",
                consumeWithinTh: "เก็บได้ 12–24 ชม.",
                consumeWithinEn: "Best within 12–24 hrs",
                storageInstructionTh: "เก็บในถุงซิปล็อกหรือกล่องปิดสนิทที่อุณหภูมิห้อง (หลีกเลี่ยงตู้เย็นเพราะจะทำให้แป้งแข็งเร็ว)",
                storageInstructionEn: "Keep airtight at room temperature (skip the fridge so butter pastry doesn't go stale).",
                reheatInstructionTh: "อุ่นด้วยหม้อทอดไร้น้ำมันหรือเตาอบ 160°C นาน 3–4 นาทีให้กรอบหอม (หลีกเลี่ยงไมโครเวฟ)",
                reheatInstructionEn: "Crisp in an air fryer or oven at 160°C for 3–4 min (avoid microwave to keep layers flaky).",
                reheatBadgeTh: "หม้อทอด 160°C · 3 นาที",
                reheatBadgeEn: "Air Fryer 160°C · 3m",
                needsReheating: true,
                safetyNoteTh: safetyNoteTh,
                safetyNoteEn: safetyNoteEn
            )
        }

        // 6. Iced Beverages (Thai Tea, Matcha, Cold Brew, Latte)
        if category == .beverage || containsAny(normalized, ["ชาไทย", "มัทฉะ", "ลาเต้", "กาแฟ", "โคลด์บรูว์", "tea", "matcha", "latte", "coffee", "cold brew"]) {
            return DishStorageAndReheatGuide(
                archetype: .icedBeverage,
                dishCategoryBadgeTh: "เครื่องดื่มบรรจุขวดพร้อมดื่ม",
                dishCategoryBadgeEn: "Bottled Chilled Drink",
                consumeWithinTh: "แช่เย็นเก็บได้ 24 ชม.",
                consumeWithinEn: "Keep chilled up to 24 hrs",
                storageInstructionTh: "แช่ตู้เย็น (≤ 4°C) ทันทีโดยเฉพาะเมนูที่มีนมสดหรือมัทฉะ เพื่อคงความหอมและปลอดภัย",
                storageInstructionEn: "Refrigerate (≤ 4°C) promptly—especially milk-based Thai tea and matcha—for safety and flavor.",
                reheatInstructionTh: "เขย่าขวดเบาๆ ก่อนเทใส่น้ำแข็งพร้อมดื่มทันที ไม่จำเป็นต้องอุ่นร้อน",
                reheatInstructionEn: "Gently shake bottle and pour over fresh ice to enjoy cold; no heating needed.",
                reheatBadgeTh: "เขย่าแล้วเทใส่น้ำแข็ง",
                reheatBadgeEn: "Shake & Pour Over Ice",
                needsReheating: false,
                safetyNoteTh: safetyNoteTh,
                safetyNoteEn: safetyNoteEn
            )
        }

        // 7. Wok Noodles (Pad Thai, Pad See Ew)
        if containsAny(normalized, ["ผัดไทย", "ผัดซีอิ๊ว", "เส้น", "ก๋วยเตี๋ยว", "pad thai", "pad see ew", "noodle"]) {
            return DishStorageAndReheatGuide(
                archetype: .wokNoodles,
                dishCategoryBadgeTh: "เมนูเส้นผัดปรุงสุก",
                dishCategoryBadgeEn: "Wok-Fried Noodles",
                consumeWithinTh: "ทานทันที หรือแช่เย็นภายใน 2 ชม.",
                consumeWithinEn: "Eat fresh or chill within 2 hrs",
                storageInstructionTh: "หากยังไม่ทานทันที ให้แช่เย็น (≤ 4°C) ภายใน 2 ชม. และควรทานให้หมดภายใน 24 ชม.",
                storageInstructionEn: "Refrigerate (≤ 4°C) within 2 hrs if saving for later, and finish within 24 hrs.",
                reheatInstructionTh: "พรมน้ำสะอาด 1 ช้อนชา คลุกเบาๆ แล้วอุ่นไมโครเวฟ 60–90 วินาที (บีบมะนาว/โรยถั่วหลังอุ่น)",
                reheatInstructionEn: "Sprinkle 1 tsp water, cover loosely, and microwave 60–90 sec (add lime & garnish after heating).",
                reheatBadgeTh: "พรมน้ำ · ไมโครเวฟ 90 วิ",
                reheatBadgeEn: "Microwave 60–90s",
                needsReheating: true,
                safetyNoteTh: safetyNoteTh,
                safetyNoteEn: safetyNoteEn
            )
        }

        // 8. Fresh Cut Fruits
        if containsAny(normalized, ["ผลไม้", "fruit"]) {
            return DishStorageAndReheatGuide(
                archetype: .freshCutFruit,
                dishCategoryBadgeTh: "ผลไม้สดหั่นพร้อมทาน",
                dishCategoryBadgeEn: "Fresh Cut Fruit",
                consumeWithinTh: "แช่เย็น · ทานภายใน 6–8 ชม.",
                consumeWithinEn: "Chilled · Enjoy within 6–8 hrs",
                storageInstructionTh: "แช่เย็นที่อุณหภูมิ ≤ 4°C ตลอดเวลาและปิดฝาให้สนิทเพื่อคงความฉ่ำสด",
                storageInstructionEn: "Keep sealed and chilled (≤ 4°C) to preserve crispness and freshness.",
                reheatInstructionTh: "ทานเย็นได้ทันทีโดยไม่ต้องอุ่น",
                reheatInstructionEn: "Ready to enjoy chilled—no heating required.",
                reheatBadgeTh: "ทานเย็นทันที",
                reheatBadgeEn: "Enjoy Chilled",
                needsReheating: false,
                safetyNoteTh: safetyNoteTh,
                safetyNoteEn: safetyNoteEn
            )
        }

        // 9. Salads & Avocado Toast
        if category == .freshProduce || containsAny(normalized, ["สลัด", "ผัก", "อาโวคาโด", "salad", "avocado"]) {
            return DishStorageAndReheatGuide(
                archetype: .freshSaladOrToast,
                dishCategoryBadgeTh: "สลัดและผักสดพร้อมทาน",
                dishCategoryBadgeEn: "Fresh Salad & Greens",
                consumeWithinTh: "ทานภายใน 4–6 ชม.",
                consumeWithinEn: "Best within 4–6 hrs",
                storageInstructionTh: "เก็บในตู้เย็น (≤ 4°C) และยังไม่ควรราดน้ำสลัดจนกว่าจะพร้อมทานเพื่อให้ผักยังกรอบ",
                storageInstructionEn: "Store chilled (≤ 4°C) and keep dressing separate until right before eating.",
                reheatInstructionTh: "ทานเย็นพร้อมน้ำสลัด (หากมีเนื้อสัตว์ย่างแยกไว้ สามารถอุ่นเฉพาะเนื้อสัตว์ 30 วินาทีได้)",
                reheatInstructionEn: "Serve crisp and chilled (warm grilled protein separately for 30 sec if preferred).",
                reheatBadgeTh: "ทานเย็น · ราดซอสก่อนทาน",
                reheatBadgeEn: "Serve Crisp & Chilled",
                needsReheating: false,
                safetyNoteTh: safetyNoteTh,
                safetyNoteEn: safetyNoteEn
            )
        }

        // 10. Sandwiches & Wraps
        if containsAny(normalized, ["แซนด์วิช", "แรป", "โทสต์", "sandwich", "wrap", "toast"]) {
            return DishStorageAndReheatGuide(
                archetype: .sandwichOrWrap,
                dishCategoryBadgeTh: "แซนด์วิชและขนมปังไส้สด",
                dishCategoryBadgeEn: "Fresh Sandwich / Wrap",
                consumeWithinTh: "ทานภายใน 6 ชม.",
                consumeWithinEn: "Enjoy within 6 hrs",
                storageInstructionTh: "ห่อปิดสนิทและแช่เย็น (≤ 4°C) ภายใน 1 ชม. เพื่อรักษาความสดของผักและซอส",
                storageInstructionEn: "Keep wrapped tight in the fridge (≤ 4°C) within 1 hr to keep fillings fresh.",
                reheatInstructionTh: "ทานเย็นได้ทันที หรือปิ้งกระทะไฟอ่อน 2 นาทีหากเป็นไส้ชีส/เนื้อร้อน (นำผักสดออกก่อนปิ้ง)",
                reheatInstructionEn: "Enjoy chilled, or toast 2 min in a dry pan for warm fillings (remove crisp lettuce first).",
                reheatBadgeTh: "ทานเย็น หรือปิ้ง 2 นาที",
                reheatBadgeEn: "Chilled or Toast 2m",
                needsReheating: false,
                safetyNoteTh: safetyNoteTh,
                safetyNoteEn: safetyNoteEn
            )
        }

        // 11. Hot Thai Rice Meals, Curries, Katsudon, Teriyaki, Khao Man Gai, Pad Krapow
        if category == .cookedMeal || storageMethod == .hotAbove63C ||
            containsAny(normalized, ["กะเพรา", "ข้าวมันไก่", "แกงเขียวหวาน", "ข้าว", "เบนโตะ", "คัตสึ", "เทอริยากิ", "rice", "curry", "bento", "chicken"])
        {
            let ageHintTh: String
            let ageHintEn: String
            if let preparedAt, Date().timeIntervalSince(preparedAt) > 2 * 3600 {
                ageHintTh = "แนะนำทานทันที หรือแช่เย็น (≤ 4°C) ภายใน 1 ชม. และทานให้หมดภายในวันนี้"
                ageHintEn = "Best enjoyed soon, or refrigerate (≤ 4°C) within 1 hr and finish today."
            } else {
                ageHintTh = "หากยังไม่ทานทันที ควรแช่ตู้เย็น (≤ 4°C) ภายใน 2 ชม. และทานให้หมดภายใน 24 ชม."
                ageHintEn = "Refrigerate (≤ 4°C) within 2 hrs if saving for later, and consume within 24 hrs."
            }
            return DishStorageAndReheatGuide(
                archetype: .hotThaiRiceMeal,
                dishCategoryBadgeTh: "อาหารปรุงสุกพร้อมทาน",
                dishCategoryBadgeEn: "Freshly Cooked Meal",
                consumeWithinTh: "ทานทันที หรือเก็บเย็นได้ 24 ชม.",
                consumeWithinEn: "Eat hot or chill up to 24 hrs",
                storageInstructionTh: ageHintTh,
                storageInstructionEn: ageHintEn,
                reheatInstructionTh: "ปิดฝาหลวมๆ (พรมน้ำบนข้าว 1 ช้อนชา) อุ่นไมโครเวฟ 90–120 วินาทีจนร้อนทั่วถึง (> 74°C)",
                reheatInstructionEn: "Cover loosely with a splash of water on rice and microwave 90–120 sec until steaming hot (> 74°C).",
                reheatBadgeTh: "ไมโครเวฟ 90–120 วิ",
                reheatBadgeEn: "Microwave 90–120s",
                needsReheating: true,
                safetyNoteTh: safetyNoteTh,
                safetyNoteEn: safetyNoteEn
            )
        }

        // 12. Clean Default Fallback by Storage Method
        let isChilled = storageMethod == .chilledBelow5C
        return DishStorageAndReheatGuide(
            archetype: .generalMeal,
            dishCategoryBadgeTh: isChilled ? "อาหารแช่เย็นพร้อมทาน" : "อาหารส่วนเกินคัดสรร",
            dishCategoryBadgeEn: isChilled ? "Chilled Surplus Food" : "Curated Surplus Meal",
            consumeWithinTh: isChilled ? "ทานภายใน 6–12 ชม." : "ทานภายในวันนี้",
            consumeWithinEn: isChilled ? "Enjoy within 6–12 hrs" : "Best enjoyed today",
            storageInstructionTh: isChilled
                ? "นำเข้าตู้เย็นช่องธรรมดา (≤ 4°C) ภายใน 1 ชม. และปิดภาชนะให้สนิท"
                : "เก็บในภาชนะปิดสนิทในที่เย็นและพ้นแสงแดด หรือแช่เย็นหากเก็บข้ามมื้อ",
            storageInstructionEn: isChilled
                ? "Refrigerate (≤ 4°C) within 1 hr in a tightly closed container."
                : "Store sealed in a cool dry place, or refrigerate if keeping for a later meal.",
            reheatInstructionTh: isChilled
                ? "ทานเย็นได้ทันที หรืออุ่นเฉพาะส่วนอาหารคาวให้ร้อนทั่วถึงก่อนทาน"
                : "อุ่นร้อนก่อนรับประทานตามความเหมาะสมของเมนูเพื่อความอร่อยและปลอดภัย",
            reheatInstructionEn: isChilled
                ? "Enjoy chilled, or heat savory portions thoroughly before eating."
                : "Reheat savory items until steaming hot before enjoying.",
            reheatBadgeTh: isChilled ? "ทานเย็น" : "อุ่นก่อนทาน",
            reheatBadgeEn: isChilled ? "Serve Chilled" : "Warm Before Eating",
            needsReheating: !isChilled,
            safetyNoteTh: safetyNoteTh,
            safetyNoteEn: safetyNoteEn
        )
    }

    /// Uses Apple NaturalLanguage tokenizer + lowercase normalization for clean Thai & English dish matching.
    private static func normalizeDishTokens(_ raw: String) -> String {
        let lower = raw.lowercased()
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.string = lower
        var words: [String] = [lower]
        tokenizer.enumerateTokens(in: lower.startIndex..<lower.endIndex) { range, _ in
            words.append(String(lower[range]))
            return true
        }
        return words.joined(separator: " ")
    }

    private static func containsAny(_ haystack: String, _ needles: [String]) -> Bool {
        needles.contains { haystack.contains($0) }
    }
}
