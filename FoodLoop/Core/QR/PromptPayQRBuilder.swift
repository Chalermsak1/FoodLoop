import Foundation

/// Authentic Thai QR Payment (PromptPay / EMVCo Merchant-Presented Mode) payload generator
/// using strict integer satang arithmetic (zero floating-point drift) and CRC-16/CCITT-FALSE checksum.
public enum PromptPayQRBuilder {
    private static let promptPayAID = "A000000677010111"

    /// Generates an authentic EMVCo dynamic PromptPay QR string for a Thai mobile/tax ID and exact integer satang amount.
    public static func buildPayload(
        proxyId: String = "0105569012882",
        amountSatang: Int,
        reference: String
    ) -> String {
        let digitsOnly = proxyId.filter(\.isNumber)
        let merchantSubTag: String
        if digitsOnly.count == 13 {
            // 13-digit National ID / Tax ID (Sub-tag 02)
            merchantSubTag = tlv("02", digitsOnly)
        } else {
            // 10-digit Thai mobile number normalized to 0066XXXXXXXXX (Sub-tag 01)
            let normalizedMobile: String
            if digitsOnly.hasPrefix("0"), digitsOnly.count >= 9 {
                normalizedMobile = "0066" + String(digitsOnly.dropFirst())
            } else if digitsOnly.hasPrefix("66") {
                normalizedMobile = "00" + digitsOnly
            } else {
                normalizedMobile = "0066812345678"
            }
            merchantSubTag = tlv("01", normalizedMobile)
        }

        let tag00 = tlv("00", "01")                                  // Payload Format Indicator
        let tag01 = tlv("01", "12")                                  // Dynamic QR (exact amount)
        let tag29 = tlv("29", tlv("00", promptPayAID) + merchantSubTag) // PromptPay Merchant Account
        let tag53 = tlv("53", "764")                                 // Currency: THB (ISO 4217)
        let tag54 = tlv("54", formatSatangAsEMVAmount(amountSatang)) // Exact THB amount from Int satang
        let tag58 = tlv("58", "TH")                                  // Country Code
        let cleanRef = String(reference.filter { $0.isLetter || $0.isNumber }.prefix(20))
        let tag62 = cleanRef.isEmpty ? "" : tlv("62", tlv("01", cleanRef))

        let payloadWithoutCRC = tag00 + tag01 + tag29 + tag53 + tag54 + tag58 + tag62 + "6304"
        let crc = crc16CCITT(payloadWithoutCRC)
        return payloadWithoutCRC + crc
    }

    /// Formats integer satang directly into EMVCo decimal string (e.g., 4550 -> "45.50", 3900 -> "39.00").
    public static func formatSatangAsEMVAmount(_ satang: Int) -> String {
        let safe = max(0, satang)
        let baht = safe / 100
        let rem = safe % 100
        return String(format: "%d.%02d", baht, rem)
    }

    /// Verifies that a PromptPay EMVCo payload ends with a valid CRC-16/CCITT-FALSE checksum.
    public static func verifyCRC(_ payload: String) -> Bool {
        guard payload.count > 8 else { return false }
        let body = String(payload.dropLast(4))
        let expected = String(payload.suffix(4)).uppercased()
        guard body.hasSuffix("6304") else { return false }
        return crc16CCITT(body) == expected
    }

    /// Computes standard EMVCo CRC-16/CCITT-FALSE (polynomial 0x1021, initial value 0xFFFF).
    public static func crc16CCITT(_ input: String) -> String {
        var crc: UInt16 = 0xFFFF
        for byte in input.utf8 {
            crc ^= UInt16(byte) << 8
            for _ in 0..<8 {
                if (crc & 0x8000) != 0 {
                    crc = (crc << 1) ^ 0x1021
                } else {
                    crc <<= 1
                }
            }
        }
        return String(format: "%04X", crc)
    }

    private static func tlv(_ tag: String, _ value: String) -> String {
        String(format: "%@%02d%@", tag, value.utf8.count, value)
    }
}
