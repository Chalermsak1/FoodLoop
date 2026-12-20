import Foundation

// MARK: - Smart Personal Allergen Protection Engine (T-12 Compliant)

/// Outcome of cross-checking a listing's allergen disclosure against a recipient's personal allergen profile.
/// Strictly obeys Spec T-12: `allergenUnknown` or empty disclosure NEVER resolves to `.compatible`.
public enum AllergenSafetyAssessment: Equatable, Hashable, Sendable {
    /// User has not configured any personal allergens (or is browsing as guest).
    case noProfileConfigured
    /// One or more listing allergens directly match the user's saved personal allergens.
    case directConflict(matched: [String])
    /// User has personal allergens saved, and the listing has unknown/unverified allergens.
    /// NEVER treated as allergen-free (T-12).
    case unverifiedListing
    /// Listing explicitly disclosed known allergens and none overlap the user's saved personal allergens.
    case compatible

    public var isDirectConflict: Bool {
        if case .directConflict = self { return true }
        return false
    }

    public var matchedAllergens: [String] {
        if case .directConflict(let matched) = self { return matched }
        return []
    }
}

public enum AllergenSafetyEngine {
    /// Canonical Thai/English synonym groups so variations like "อาหารทะเล", "กุ้ง", "แป้งสาลี", "gluten"
    /// reliably trigger safety matches even when phrased differently between profile & store listing.
    private static let synonymGroups: [[String]] = [
        ["ไข่", "ไข่ไก่", "ไข่เป็ด", "egg", "eggs"],
        ["นม", "นมวัว", "เนย", "ชีส", "ครีม", "โยเกิร์ต", "milk", "dairy", "butter", "cheese"],
        ["ถั่วลิสง", "peanut", "peanuts"],
        ["ถั่วเปลือกแข็ง", "อัลมอนด์", "เม็ดมะม่วงหิมพานต์", "วอลนัท", "พิสตาชิโอ", "เฮเซลนัท", "tree nut", "tree nuts", "almond", "cashew"],
        ["ถั่วเหลือง", "ซีอิ๊ว", "เต้าหู้", "มิโซะ", "soy", "soya"],
        ["แป้งสาลี / กลูเตน", "แป้งสาลี", "กลูเตน", "ข้าวสาลี", "wheat / gluten", "wheat", "gluten"],
        ["กุ้ง / สัตว์มีเปลือก", "กุ้ง", "ปู", "หอย", "ปลาหมึก", "อาหารทะเล", "สัตว์มีเปลือก", "shellfish / shrimp", "shellfish", "shrimp", "prawn", "crab", "seafood"],
        ["ปลา", "น้ำปลา", "อาหารทะเล", "fish", "seafood"],
        ["งา", "น้ำมันงา", "sesame"],
        ["กะทิ", "มะพร้าว", "coconut", "coconut milk"],
        ["เนื้อหมู", "หมู", "หมูกรอบ", "หมูสับ", "หมูย่าง", "หมูแดง", "เบคอน", "แฮม", "pork", "bacon", "ham"],
        ["เนื้อวัว", "beef", "steak", "wagyu"],
        ["อาหารเผ็ด", "เผ็ด", "พริก", "กะเพรา", "แกงเขียวหวาน", "ต้มยำ", "ส้มตำ", "spicy", "chili", "chilli"],
        ["ผงชูรส", "msg", "monosodium glutamate"],
        ["แอลกอฮอล์", "เหล้า", "เบียร์", "ไวน์", "alcohol", "wine", "beer"]
    ]

    /// Dietary sensitivity groups that are also checked against a listing's title and description
    /// (so e.g. selecting "เนื้อหมู / Pork" or "อาหารเผ็ด / Spicy" filters dishes like Grilled Pork Salad or Pad Krapow).
    private static let dietarySensitivityKeywordGroups: [[String]] = [
        ["เนื้อหมู", "หมู", "หมูกรอบ", "หมูสับ", "หมูย่าง", "หมูแดง", "เบคอน", "แฮม", "pork", "bacon", "ham"],
        ["เนื้อวัว", "เนื้อตุ๋น", "beef", "steak", "wagyu"],
        ["อาหารเผ็ด", "เผ็ด", "พริก", "กะเพรา", "แกงเขียวหวาน", "ต้มยำ", "ส้มตำ", "spicy", "chili", "chilli"],
        ["ผงชูรส", "msg", "monosodium glutamate"],
        ["แอลกอฮอล์", "เหล้า", "เบียร์", "ไวน์", "alcohol", "wine", "beer"]
    ]

    /// Cross-checks a food listing against the signed-in seeker's `personalAllergens` & food sensitivities.
    public static func assess(
        listing: FoodListing,
        personalAllergens: [String]
    ) -> AllergenSafetyAssessment {
        let cleanedPersonal = personalAllergens
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard !cleanedPersonal.isEmpty else {
            return .noProfileConfigured
        }

        // Spec T-12: Unknown or empty disclosure MUST NEVER be treated as compatible/allergen-free.
        if listing.allergenUnknown || listing.allergenDisclosure.isEmpty {
            return .unverifiedListing
        }

        let canonicalSet = Set(PilotPolicy.commonAllergens.map(normalize))
        let searchableListingText = normalize("\(listing.title) \(listing.description)")

        var matched: [String] = []
        for userAllergen in cleanedPersonal {
            let matchesDeclaredAllergen = listing.allergenDisclosure.contains(where: { allergensMatch(userAllergen, $0) })
            let matchesSensitivityText = matchesFoodSensitivity(
                userAllergen,
                inNormalizedText: searchableListingText,
                canonicalAllergenSet: canonicalSet
            )
            if matchesDeclaredAllergen || matchesSensitivityText {
                if !matched.contains(userAllergen) {
                    matched.append(userAllergen)
                }
            }
        }

        if !matched.isEmpty {
            return .directConflict(matched: matched)
        }

        return .compatible
    }

    /// Safely checks dietary sensitivities (like pork, beef, spicy, MSG, alcohol, or custom user-entered ingredients)
    /// against listing title & description without triggering false substring positives on short canonical allergens.
    private static func matchesFoodSensitivity(
        _ userItem: String,
        inNormalizedText normalizedText: String,
        canonicalAllergenSet: Set<String>
    ) -> Bool {
        let key = normalize(userItem)
        guard !key.isEmpty else { return false }

        for group in dietarySensitivityKeywordGroups {
            let normalizedGroup = group.map(normalize)
            if normalizedGroup.contains(where: { $0 == key || key.contains($0) || $0.contains(key) }) {
                return normalizedGroup.contains(where: { normalizedText.contains($0) })
            }
        }

        // Custom free-text food sensitivity not covered by canonical T-12 allergens
        guard !canonicalAllergenSet.contains(key), key.count >= 3 else {
            return false
        }
        return normalizedText.contains(key)
    }

    /// Evaluates whether a listing passes the Seeker's active Smart Allergen filter on Discover.
    public static func passesSmartFilter(
        listing: FoodListing,
        personalAllergens: [String],
        hideConflicts: Bool,
        hideUnverified: Bool = false
    ) -> Bool {
        guard hideConflicts || hideUnverified else { return true }
        switch assess(listing: listing, personalAllergens: personalAllergens) {
        case .noProfileConfigured, .compatible:
            return true
        case .directConflict:
            return !hideConflicts
        case .unverifiedListing:
            return !hideUnverified
        }
    }

    /// Counts how many listings in a set conflict with the user's personal allergens.
    public static func countConflicts(
        in listings: [FoodListing],
        personalAllergens: [String]
    ) -> Int {
        guard !personalAllergens.isEmpty else { return 0 }
        return listings.filter { assess(listing: $0, personalAllergens: personalAllergens).isDirectConflict }.count
    }

    /// Symmetric normalized + synonym-aware comparison between a profile allergen and a listing allergen.
    public static func allergensMatch(_ lhs: String, _ rhs: String) -> Bool {
        let a = normalize(lhs)
        let b = normalize(rhs)
        guard !a.isEmpty, !b.isEmpty else { return false }
        if a == b || a.contains(b) || b.contains(a) {
            return true
        }

        // Check shared canonical synonym group(s)
        for group in synonymGroups {
            let normalizedGroup = group.map(normalize)
            let aInGroup = normalizedGroup.contains(where: { $0 == a || a.contains($0) || $0.contains(a) })
            let bInGroup = normalizedGroup.contains(where: { $0 == b || b.contains($0) || $0.contains(b) })
            if aInGroup && bInGroup {
                return true
            }
        }
        return false
    }

    private static func normalize(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
