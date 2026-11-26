import Foundation
import NaturalLanguage

// MARK: - On-Device NaturalLanguage Bilingual Smart Meal Search

public struct ParsedMealSearchIntent: Equatable, Sendable {
    public let rawQuery: String
    public let priceMode: PriceMode?
    public let category: FoodCategory?
    public let excludedAllergens: [String]
    public let residualKeywords: [String]
    public let dominantLanguageCode: String?

    public var hasStructuredIntent: Bool {
        priceMode != nil || category != nil || !excludedAllergens.isEmpty
    }

    public init(
        rawQuery: String,
        priceMode: PriceMode?,
        category: FoodCategory?,
        excludedAllergens: [String],
        residualKeywords: [String],
        dominantLanguageCode: String?
    ) {
        self.rawQuery = rawQuery
        self.priceMode = priceMode
        self.category = category
        self.excludedAllergens = excludedAllergens
        self.residualKeywords = residualKeywords
        self.dominantLanguageCode = dominantLanguageCode
    }
}

/// Uses Apple's `NaturalLanguage` (`NLLanguageRecognizer` + `NLTagger`) on-device to parse
/// natural bilingual Thai & English meal searches such as:
/// - `"free bakery no peanuts"`
/// - `"เบเกอรี่ฟรี ไม่ใส่ถั่ว"`
/// - `"cheap pad thai without dairy"`
public enum SmartNaturalLanguageSearch {
    private static let freeTerms = Set(["free", "แจกฟรี", "ฟรี", "ปันอิ่ม", "0บาท", "฿0"])
    private static let discountedTerms = Set(["cheap", "deal", "deals", "discount", "discounted", "sale", "ลดราคา", "ราคาพิเศษ", "ลด", "คุ้ม"])
    private static let negationTriggers = ["no ", "without ", "avoid ", "allergic to ", "free of ", "ไม่ใส่", "ไม่มี", "ไม่กิน", "ไม่เอา", "ปลอด", "แพ้"]

    private static let allergenExclusionMap: [(canonical: String, triggers: [String])] = [
        ("ถั่วลิสง", ["peanut", "peanuts", "nut", "nuts", "ถั่วลิสง", "ถั่ว"]),
        ("นม", ["dairy", "milk", "lactose", "cheese", "butter", "นม", "เนย", "ชีส"]),
        ("ไข่", ["egg", "eggs", "ไข่"]),
        ("กะทิ", ["coconut", "กะทิ"]),
        ("กุ้ง / สัตว์มีเปลือก", ["shrimp", "prawn", "shellfish", "seafood", "กุ้ง", "อาหารทะเล"]),
        ("แป้งสาลี / กลูเตน", ["gluten", "wheat", "กลูเตน", "แป้งสาลี"]),
        ("ถั่วเหลือง", ["soy", "soya", "ถั่วเหลือง"]),
        ("งา", ["sesame", "งา"])
    ]

    private static let categoryMap: [(category: FoodCategory, terms: [String])] = [
        (.bakery, ["bakery", "bread", "croissant", "cake", "pastry", "dessert", "sweet", "เบเกอรี่", "ขนมปัง", "ครัวซองต์", "เค้ก", "ของหวาน"]),
        (.beverage, ["coffee", "tea", "matcha", "latte", "drink", "beverage", "เครื่องดื่ม", "กาแฟ", "ชา", "มัทฉะ", "ลาเต้"]),
        (.freshProduce, ["fruit", "fruits", "salad", "veg", "vegetable", "organic", "ผลไม้", "ผัก", "สลัด"]),
        (.cookedMeal, ["meal", "rice", "noodle", "curry", "bento", "lunch", "dinner", "ข้าว", "อาหาร", "แกง", "ก๋วยเตี๋ยว", "เบนโตะ"])
    ]

    private static let stopWords = Set([
        "find", "show", "me", "near", "nearby", "food", "meal", "meals", "with", "no", "without", "avoid", "and", "or", "a", "the", "for", "in", "bangkok",
        "หา", "ขอ", "อยากกิน", "ใกล้ฉัน", "แถวนี้", "ไม่ใส่", "ไม่มี", "ไม่กิน", "ไม่เอา", "ปลอด", "แพ้", "และ", "หรือ"
    ])

    public static func parse(_ query: String) -> ParsedMealSearchIntent {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ParsedMealSearchIntent(
                rawQuery: "",
                priceMode: nil,
                category: nil,
                excludedAllergens: [],
                residualKeywords: [],
                dominantLanguageCode: nil
            )
        }

        let lowered = trimmed.lowercased()

        // 1. Detect query language via NLLanguageRecognizer
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(trimmed)
        let dominantLang = recognizer.dominantLanguage?.rawValue

        // 2. Tokenize words with NLTagger (handles Thai word boundaries automatically!)
        var tokens: [String] = []
        let tagger = NLTagger(tagSchemes: [.tokenType])
        tagger.string = lowered
        tagger.enumerateTags(in: lowered.startIndex..<lowered.endIndex, unit: .word, scheme: .tokenType, options: [.omitWhitespace, .omitPunctuation]) { _, range in
            let w = String(lowered[range]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !w.isEmpty { tokens.append(w) }
            return true
        }

        // 3. Extract negative allergen exclusions (`no peanuts`, `peanut-free`, `ไม่มีถั่ว`, `ไม่ใส่นม`)
        var excludedAllergens: [String] = []
        var consumedAllergenWords = Set<String>()

        for entry in allergenExclusionMap {
            for trig in entry.triggers {
                let hyphenFree = "\(trig)-free"
                let spaceFree = "\(trig) free"
                let negatedMatch = negationTriggers.contains { neg in
                    lowered.contains("\(neg)\(trig)")
                }
                if negatedMatch || lowered.contains(hyphenFree) || lowered.contains(spaceFree) {
                    if !excludedAllergens.contains(entry.canonical) {
                        excludedAllergens.append(entry.canonical)
                    }
                    consumedAllergenWords.insert(trig)
                }
            }
        }

        // 4. Price mode intent (ensure "peanut-free" does NOT falsely trigger .free price mode!)
        var cleanedForPrice = lowered
        for w in consumedAllergenWords {
            cleanedForPrice = cleanedForPrice.replacingOccurrences(of: "\(w)-free", with: "")
            cleanedForPrice = cleanedForPrice.replacingOccurrences(of: "\(w) free", with: "")
        }

        var priceMode: PriceMode?
        let priceTokens = cleanedForPrice.split(whereSeparator: { $0.isWhitespace || $0 == "," }).map(String.init)
        if priceTokens.contains(where: { freeTerms.contains($0) }) || tokens.contains(where: { $0 == "แจกฟรี" || $0 == "ฟรี" }) {
            priceMode = .free
        } else if priceTokens.contains(where: { discountedTerms.contains($0) }) || tokens.contains(where: { discountedTerms.contains($0) }) {
            priceMode = .discounted
        }

        // 5. Category intent
        var detectedCategory: FoodCategory?
        var consumedCategoryTerms = Set<String>()
        for entry in categoryMap {
            if let hit = entry.terms.first(where: { tokens.contains($0) || lowered.contains($0) }) {
                detectedCategory = entry.category
                consumedCategoryTerms.insert(hit)
                break
            }
        }

        // 6. Residual dish / store keywords
        let residual = tokens.filter { tok in
            !stopWords.contains(tok)
                && !freeTerms.contains(tok)
                && !discountedTerms.contains(tok)
                && !consumedAllergenWords.contains(tok)
                && !consumedCategoryTerms.contains(tok)
                && tok.count >= 2
        }

        return ParsedMealSearchIntent(
            rawQuery: trimmed,
            priceMode: priceMode,
            category: detectedCategory,
            excludedAllergens: excludedAllergens,
            residualKeywords: residual,
            dominantLanguageCode: dominantLang
        )
    }

    /// Evaluates whether a listing satisfies a parsed `NaturalLanguage` query intent,
    /// strictly respecting T-12 allergen safety (never letting conflicting or undisclosed dishes pass an exclusion!).
    @MainActor
    public static func matches(listing: FoodListing, intent: ParsedMealSearchIntent) -> Bool {
        if let wantedPrice = intent.priceMode, listing.priceMode != wantedPrice {
            return false
        }
        if let wantedCat = intent.category, listing.category != wantedCat {
            return false
        }
        if !intent.excludedAllergens.isEmpty {
            let assessment = AllergenSafetyEngine.assess(listing: listing, personalAllergens: intent.excludedAllergens)
            switch assessment {
            case .directConflict, .unverifiedListing:
                return false
            case .compatible, .noProfileConfigured:
                break
            }
        }
        if !intent.residualKeywords.isEmpty {
            let searchable = [
                listing.title,
                FL.listingTitle(listing.title),
                listing.providerName,
                FL.providerName(listing.providerName),
                listing.description,
                FL.category(listing.category),
                listing.category.displayNameTh
            ].joined(separator: " ").lowercased()

            let allMatch = intent.residualKeywords.allSatisfy { searchable.contains($0) }
            if !allMatch {
                return false
            }
        }
        return true
    }
}
