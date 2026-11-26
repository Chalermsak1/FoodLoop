import Foundation

/// Integer-only THB satang formatter (Spec Section 5.1: NEVER use Double for currency).
public enum THBFormatter {
    public static func format(satang: Int) -> String {
        let baht = satang / 100
        let rem = abs(satang % 100)
        if rem == 0 {
            return "฿\(baht)"
        }
        return String(format: "฿%d.%02d", baht, rem)
    }

    public static func parseBahtStringToSatang(_ raw: String) -> Int? {
        let cleaned = raw
            .replacingOccurrences(of: "฿", with: "")
            .replacingOccurrences(of: ",", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }
        let parts = cleaned.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2 else { return nil }
        guard let baht = Int(parts[0]), baht >= 0 else { return nil }
        if parts.count == 1 {
            return baht * 100
        }
        let fracRaw = String(parts[1])
        guard fracRaw.count <= 2, let fracVal = Int(fracRaw.padding(toLength: 2, withPad: "0", startingAt: 0)) else {
            return nil
        }
        return baht * 100 + fracVal
    }
}

/// Timezone-locked Asia/Bangkok formatting for pilot UI (Spec Section 9.1).
public enum BangkokDateFormatter {
    public static let bangkokTimeZone = TimeZone(identifier: "Asia/Bangkok") ?? .current

    private static let timeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "th_TH")
        df.timeZone = bangkokTimeZone
        df.dateFormat = "HH:mm"
        return df
    }()

    private static let dayTimeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "th_TH")
        df.timeZone = bangkokTimeZone
        df.dateFormat = "d MMM HH:mm"
        return df
    }()

    private static let dayTimeFormatterEn: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US")
        df.timeZone = bangkokTimeZone
        df.dateFormat = "d MMM HH:mm"
        return df
    }()

    public static func timeString(_ date: Date) -> String {
        timeFormatter.string(from: date)
    }

    public static func pickupWindowString(start: Date, end: Date, now: Date = Date()) -> String {
        let isEn = FoodLoopLanguageManager.currentLanguageThreadSafe == .english
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = bangkokTimeZone
        let df = isEn ? dayTimeFormatterEn : dayTimeFormatter
        let prefix = cal.isDate(start, inSameDayAs: now)
            ? (isEn ? "Today" : "วันนี้")
            : df.string(from: start).components(separatedBy: " ").prefix(2).joined(separator: " ")
        return isEn
            ? "\(prefix) \(timeString(start)) – \(timeString(end))"
            : "\(prefix) \(timeString(start)) – \(timeString(end)) น."
    }

    public static func pickupUntilString(_ end: Date, now: Date = Date()) -> String {
        let isEn = FoodLoopLanguageManager.currentLanguageThreadSafe == .english
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = bangkokTimeZone
        if cal.isDate(end, inSameDayAs: now) {
            return isEn ? "Today \(timeString(end))" : "วันนี้ \(timeString(end)) น."
        }
        return isEn ? dayTimeFormatterEn.string(from: end) : "\(dayTimeFormatter.string(from: end)) น."
    }

    public static func remainingCountdownString(until end: Date, now: Date = Date()) -> String {
        let isEn = FoodLoopLanguageManager.currentLanguageThreadSafe == .english
        let seconds = Int(end.timeIntervalSince(now))
        if seconds <= 0 {
            return isEn ? "Pickup ended" : "หมดเวลารับแล้ว"
        }
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        let secs = seconds % 60
        if hours > 0 {
            return isEn
                ? String(format: "%dh %02dm", hours, minutes)
                : String(format: "%d ชม. %02d นาที", hours, minutes)
        }
        return isEn
            ? String(format: "%02d:%02d min", minutes, secs)
            : String(format: "%02d:%02d นาที", minutes, secs)
    }
}

public enum DistanceFormatter {
    public static func format(meters: Double) -> String {
        let isEn = FoodLoopLanguageManager.currentLanguageThreadSafe == .english
        if meters < 1000 {
            let rounded = max(50, Int((meters / 50.0).rounded()) * 50)
            return isEn ? "\(rounded) m" : "\(rounded) ม."
        }
        return isEn ? String(format: "%.1f km", meters / 1000.0) : String(format: "%.1f กม.", meters / 1000.0)
    }
}

/// Client-side domain validation mirroring backend rules (Spec Section 5 & 13.2).
public enum ListingValidator {
    public static func validate(_ input: CreateListingInput, now: Date = Date()) -> [String] {
        let isEn = FoodLoopLanguageManager.currentLanguageThreadSafe == .english
        var errors: [String] = []
        if input.title.trimmingCharacters(in: .whitespacesAndNewlines).count < 2 {
            errors.append(isEn ? "Please enter a dish title (at least 2 characters)" : "กรุณาระบุชื่ออาหารอย่างน้อย 2 ตัวอักษร")
        }
        if input.description.trimmingCharacters(in: .whitespacesAndNewlines).count < 2 {
            errors.append(isEn ? "Please add a short dish description" : "กรุณาระบุคำอธิบายอาหารสั้นๆ")
        }
        if input.totalQuantity < 1 || input.totalQuantity > PilotPolicy.maxUnitsPerListing {
            errors.append(isEn ? "Quantity must be between 1 and \(PilotPolicy.maxUnitsPerListing) portions" : "จำนวนอาหารต้องอยู่ระหว่าง 1 – \(PilotPolicy.maxUnitsPerListing) ชุด")
        }
        switch input.priceMode {
        case .free:
            if input.offerPriceSatang != 0 || input.originalPriceSatang != nil {
                errors.append(isEn ? "Free items must have ฿0 price and no original price" : "รายการแจกฟรีต้องมีราคา 0 บาท และไม่มีราคาเดิม")
            }
        case .discounted:
            if input.offerPriceSatang <= 0 {
                errors.append(isEn ? "Special price must be greater than ฿0" : "กรุณาระบุราคาพิเศษมากกว่า 0 บาท")
            }
            if let original = input.originalPriceSatang, original <= input.offerPriceSatang {
                errors.append(isEn ? "Original price must be higher than the discounted price" : "ราคาเดิมต้องมากกว่าราคาพิเศษ")
            }
        }
        if input.preparedAt > now.addingTimeInterval(60) {
            errors.append(isEn ? "Preparation time cannot be in the future" : "เวลาเตรียมอาหารต้องไม่อยู่ในอนาคต")
        }
        if input.pickupStartAt >= input.pickupEndAt {
            errors.append(isEn ? "Pickup start time must be before cutoff time" : "เวลาเริ่มรับต้องก่อนเวลาสิ้นสุดการรับ")
        }
        if input.pickupEndAt <= now {
            errors.append(isEn ? "Pickup cutoff time must be in the future" : "เวลาสิ้นสุดการรับต้องอยู่ในอนาคต")
        }
        if !input.storageAttestation {
            errors.append(isEn ? "Please confirm food was never served and meets storage hygiene standards" : "กรุณายืนยันว่าอาหารไม่เคยผ่านการเสิร์ฟและเก็บรักษาตามมาตรฐาน")
        }
        if !input.allergenUnknown && input.allergenDisclosure.isEmpty {
            errors.append(isEn ? "Select allergens or mark \"Undisclosed / Unverified\" (never defaults to safe)" : "กรุณาระบุสารก่อภูมิแพ้ หรือเลือก \"ไม่ทราบ/ไม่สามารถยืนยัน\" (ไม่ตั้งค่าเริ่มต้นว่าไม่มีสารก่อภูมิแพ้)")
        }
        return errors
    }
}
