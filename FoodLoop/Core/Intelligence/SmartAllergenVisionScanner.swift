import Foundation
import NaturalLanguage
import UIKit
@preconcurrency import Vision

// MARK: - On-Device Vision + NaturalLanguage Ingredient & Allergen Scanner

public struct VisionAllergenScanResult: Equatable, Sendable {
    public let recognizedTextLines: [String]
    public let detectedAllergens: [String]
    public let suggestedCategory: FoodCategory?
    public let visualLabels: [String]
    public let dominantLanguageCode: String?

    public init(
        recognizedTextLines: [String],
        detectedAllergens: [String],
        suggestedCategory: FoodCategory?,
        visualLabels: [String],
        dominantLanguageCode: String?
    ) {
        self.recognizedTextLines = recognizedTextLines
        self.detectedAllergens = detectedAllergens
        self.suggestedCategory = suggestedCategory
        self.visualLabels = visualLabels
        self.dominantLanguageCode = dominantLanguageCode
    }

    public var hasAnyFindings: Bool {
        !detectedAllergens.isEmpty || suggestedCategory != nil || !recognizedTextLines.isEmpty
    }
}

/// 100% On-Device Apple `Vision` (`VNRecognizeTextRequest` + `VNClassifyImageRequest`) and
/// `NaturalLanguage` (`NLTagger` + `NLLanguageRecognizer`) analyzer that scans dish or
/// packaging-label photos to automatically detect canonical FoodLoop allergens and suggest
/// the listing category — preventing accidental allergen omission without any cloud latency.
public enum SmartAllergenVisionScanner {
    /// Canonical FoodLoop Thai allergen keys mapped to bilingual OCR & NLTagger keywords.
    private static let allergenLexicon: [(canonical: String, keywords: [String])] = [
        ("ถั่วลิสง", ["ถั่วลิสง", "ถั่วลิสงบด", "peanut", "peanuts", "groundnut", "arachis", "satay"]),
        ("ถั่วเปลือกแข็ง", ["ถั่วเปลือกแข็ง", "อัลมอนด์", "เม็ดมะม่วง", "วอลนัท", "พิสตาชิโอ", "almond", "almonds", "walnut", "cashew", "hazelnut", "pistachio", "pecan", "tree nut", "macadamia"]),
        ("นม", ["นม", "นมวัว", "เนย", "ครีม", "ชีส", "โยเกิร์ต", "เวย์", "milk", "dairy", "butter", "cream", "cheese", "lactose", "whey", "yogurt", "latte", "croissant"]),
        ("ไข่", ["ไข่", "ไข่ไก่", "ไข่ดาว", "ไข่ต้ม", "มายองเนส", "egg", "eggs", "yolk", "albumin", "mayonnaise"]),
        ("กะทิ", ["กะทิ", "มะพร้าว", "coconut", "coconut milk", "coconut cream"]),
        ("กุ้ง / สัตว์มีเปลือก", ["กุ้ง", "ปู", "หอย", "ปลาหมึก", "อาหารทะเล", "สัตว์มีเปลือก", "shrimp", "prawn", "prawns", "crab", "shellfish", "crustacean", "seafood", "lobster", "oyster", "squid"]),
        ("ปลา", ["ปลา", "น้ำปลา", "แซลมอน", "ทูน่า", "fish", "fish sauce", "salmon", "tuna", "anchovy"]),
        ("แป้งสาลี / กลูเตน", ["แป้งสาลี", "กลูเตน", "ขนมปัง", "เบเกอรี่", "พาสต้า", "ครัวซองต์", "เค้ก", "wheat", "wheat flour", "gluten", "flour", "bread", "croissant", "pastry", "cake", "pasta", "barley"]),
        ("ถั่วเหลือง", ["ถั่วเหลือง", "ซีอิ๊ว", "เต้าหู้", "มิโซะ", "soy", "soya", "soybean", "tofu", "soy sauce", "edamame", "miso"]),
        ("งา", ["งา", "งาขาว", "งาดำ", "น้ำมันงา", "sesame", "tahini"])
    ]

    private static let categoryLexicon: [(category: FoodCategory, keywords: [String])] = [
        (.bakery, ["croissant", "bread", "bakery", "cake", "pastry", "muffin", "donut", "cookie", "tart", "pie", "sourdough", "ครัวซองต์", "เบเกอรี่", "เค้ก", "ขนมปัง", "พาย", "ขนมหวาน", "ข้าวเหนียวมะม่วง"]),
        (.beverage, ["coffee", "latte", "tea", "matcha", "juice", "smoothie", "drink", "beverage", "espresso", "cold brew", "กาแฟ", "ชาไทย", "มัทฉะ", "ลาเต้", "เครื่องดื่ม", "น้ำผลไม้"]),
        (.freshProduce, ["fruit", "salad", "vegetable", "produce", "organic", "greens", "apple", "mango", "melon", "ผัก", "ผลไม้", "สลัด", "ออร์แกนิก"]),
        (.cookedMeal, ["rice", "noodle", "pad thai", "curry", "chicken", "pork", "bento", "soup", "stir fry", "meal", "dish", "ข้าว", "ผัดไทย", "แกง", "กะเพรา", "ก๋วยเตี๋ยว", "เบนโตะ", "อาหาร"])
    ]

    /// Runs `VNRecognizeTextRequest` (Thai + English accurate OCR) and `VNClassifyImageRequest`
    /// on a background task, then extracts allergens and dish category using `NaturalLanguage`.
    public static func analyze(image: UIImage) async -> VisionAllergenScanResult {
        guard let cgImage = image.cgImage else {
            return VisionAllergenScanResult(
                recognizedTextLines: [],
                detectedAllergens: [],
                suggestedCategory: nil,
                visualLabels: [],
                dominantLanguageCode: nil
            )
        }

        return await Task.detached(priority: .userInitiated) {
            var recognizedLines: [String] = []
            var visualLabels: [String] = []

            let textRequest = VNRecognizeTextRequest()
            textRequest.recognitionLevel = .accurate
            textRequest.usesLanguageCorrection = true
            textRequest.recognitionLanguages = ["th-TH", "en-US"]

            let classifyRequest = VNClassifyImageRequest()

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([textRequest, classifyRequest])
            } catch {
                // Retry OCR standalone if image classification is unavailable on a simulator target.
                try? handler.perform([textRequest])
            }

            if let textObservations = textRequest.results {
                recognizedLines = textObservations
                    .compactMap { $0.topCandidates(1).first?.string.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
            }

            if let classObservations = classifyRequest.results {
                visualLabels = classObservations
                    .filter { $0.confidence >= 0.18 }
                    .prefix(6)
                    .map(\.identifier)
            }

            return extractAllergensAndCategory(from: recognizedLines, visualLabels: visualLabels)
        }.value
    }

    /// Pure deterministic `NaturalLanguage` extraction combining `NLLanguageRecognizer` and `NLTagger`
    /// over OCR text lines and Vision classification labels.
    public static func extractAllergensAndCategory(
        from textLines: [String],
        visualLabels: [String] = []
    ) -> VisionAllergenScanResult {
        let joinedText = textLines.joined(separator: " ")
        let combinedCorpus = (textLines + visualLabels).joined(separator: " ").lowercased()

        // 1. Detect dominant language via NaturalLanguage
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(joinedText)
        let dominantLang = recognizer.dominantLanguage?.rawValue

        // 2. Tokenize words cleanly with NLTagger (handles Thai word segmentation natively!)
        var tokenSet = Set<String>()
        let tagger = NLTagger(tagSchemes: [.tokenType])
        tagger.string = combinedCorpus
        let fullRange = combinedCorpus.startIndex..<combinedCorpus.endIndex
        tagger.enumerateTags(in: fullRange, unit: .word, scheme: .tokenType, options: [.omitWhitespace, .omitPunctuation]) { _, range in
            let token = String(combinedCorpus[range]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !token.isEmpty {
                tokenSet.insert(token)
            }
            return true
        }

        // 3. Match canonical FoodLoop allergens via both NLTagger tokens and multi-word phrase checks
        var foundAllergens: [String] = []
        for entry in allergenLexicon {
            let matched = entry.keywords.contains { keyword in
                let lower = keyword.lowercased()
                return tokenSet.contains(lower) || combinedCorpus.contains(lower)
            }
            if matched, !foundAllergens.contains(entry.canonical) {
                foundAllergens.append(entry.canonical)
            }
        }

        // 4. Infer best matching FoodCategory
        var bestCategory: FoodCategory?
        var bestScore = 0
        for entry in categoryLexicon {
            let score = entry.keywords.reduce(0) { acc, kw in
                let lower = kw.lowercased()
                return acc + ((tokenSet.contains(lower) || combinedCorpus.contains(lower)) ? 1 : 0)
            }
            if score > bestScore {
                bestScore = score
                bestCategory = entry.category
            }
        }

        return VisionAllergenScanResult(
            recognizedTextLines: textLines,
            detectedAllergens: foundAllergens,
            suggestedCategory: bestCategory,
            visualLabels: visualLabels,
            dominantLanguageCode: dominantLang
        )
    }

    /// Generates a crisp bilingual Thai/English food packaging label `UIImage` for 1-tap Vision OCR
    /// demonstration on iOS Simulator (runs the real `VNRecognizeTextRequest` + `NLTagger` pipeline!).
    @MainActor
    public static func makeDemoIngredientLabelImage() -> UIImage {
        let size = CGSize(width: 820, height: 460)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            UIColor(red: 0.99, green: 0.98, blue: 0.95, alpha: 1.0).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))

            let borderRect = CGRect(x: 24, y: 24, width: size.width - 48, height: size.height - 48)
            let borderPath = UIBezierPath(roundedRect: borderRect, cornerRadius: 20)
            UIColor(red: 0.08, green: 0.40, blue: 0.21, alpha: 1.0).setStroke()
            borderPath.lineWidth = 4
            borderPath.stroke()

            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 34, weight: .bold),
                .foregroundColor: UIColor(red: 0.08, green: 0.35, blue: 0.19, alpha: 1.0)
            ]
            let bodyAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 25, weight: .semibold),
                .foregroundColor: UIColor(red: 0.14, green: 0.17, blue: 0.15, alpha: 1.0)
            ]
            let alertAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 24, weight: .bold),
                .foregroundColor: UIColor(red: 0.72, green: 0.16, blue: 0.14, alpha: 1.0)
            ]

            NSString(string: "ARTISAN BUTTER CROISSANT BOX").draw(at: CGPoint(x: 54, y: 58), withAttributes: titleAttrs)
            NSString(string: "Freshly Baked Bakery · Surplus Pack").draw(at: CGPoint(x: 54, y: 112), withAttributes: bodyAttrs)
            NSString(string: "Ingredients: Wheat Flour, French Butter,").draw(at: CGPoint(x: 54, y: 176), withAttributes: bodyAttrs)
            NSString(string: "Fresh Milk, Free-Range Egg, Roasted Peanuts").draw(at: CGPoint(x: 54, y: 218), withAttributes: bodyAttrs)
            NSString(string: "ALLERGEN INFO: Contains Gluten, Dairy, Egg, Peanuts").draw(at: CGPoint(x: 54, y: 292), withAttributes: alertAttrs)
            NSString(string: "Keep Sealed · Best Before Today 20:00").draw(at: CGPoint(x: 54, y: 356), withAttributes: bodyAttrs)
        }
    }
}
