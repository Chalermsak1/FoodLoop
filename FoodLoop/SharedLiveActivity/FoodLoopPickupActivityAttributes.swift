import Foundation
import SwiftUI

#if canImport(ActivityKit)
import ActivityKit
#endif

// MARK: - Zero-PII Shared Live Activity Contract (Compiled by FoodLoop App + FoodLoopLiveActivityExtension)

/// Granular operational pickup stage mirrored to iOS Lock Screen & Dynamic Island.
/// Mirrors `FoodPreparationStage` raw values (0...4) without pulling main-app dependencies into the Widget Extension.
public enum FoodLoopPickupActivityStage: Int, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case orderReceived = 0
    case preparingInKitchen = 1
    case safetyCheckedAndPacked = 2
    case readyAtCounter = 3
    case handedOver = 4

    public var id: Int { rawValue }

    public var progressFraction: Double {
        switch self {
        case .orderReceived: return 0.18
        case .preparingInKitchen: return 0.42
        case .safetyCheckedAndPacked: return 0.68
        case .readyAtCounter: return 0.90
        case .handedOver: return 1.0
        }
    }

    public var systemImage: String {
        switch self {
        case .orderReceived: return "bell.badge.fill"
        case .preparingInKitchen: return "flame.fill"
        case .safetyCheckedAndPacked: return "checkmark.shield.fill"
        case .readyAtCounter: return "takeoutbag.and.cup.and.straw.fill"
        case .handedOver: return "checkmark.seal.fill"
        }
    }

    public func shortBadge(isThai: Bool) -> String {
        switch self {
        case .orderReceived:
            return isThai ? "รับจองแล้ว" : "Ordered"
        case .preparingInKitchen:
            return isThai ? "กำลังเตรียม" : "Prepping"
        case .safetyCheckedAndPacked:
            return isThai ? "แพ็กพร้อม" : "Packed"
        case .readyAtCounter:
            return isThai ? "พร้อมรับ!" : "Ready!"
        case .handedOver:
            return isThai ? "รับแล้ว ✓" : "Rescued ✓"
        }
    }

    public func headline(isThai: Bool) -> String {
        switch self {
        case .orderReceived:
            return isThai ? "ร้านรับคำสั่งจองแล้ว" : "Store received your reservation"
        case .preparingInKitchen:
            return isThai ? "กำลังจัดเตรียมอาหารในครัว" : "Kitchen is preparing your meal"
        case .safetyCheckedAndPacked:
            return isThai ? "ตรวจอุณหภูมิ & แพ็กปิดสนิทแล้ว" : "Safety-checked & sealed for pickup"
        case .readyAtCounter:
            return isThai ? "พร้อมรับที่เคาน์เตอร์ · แสดง QR ได้เลย" : "Ready at counter · Show QR pass"
        case .handedOver:
            return isThai ? "สแกน QR ส่งมอบอาหารสำเร็จแล้ว!" : "QR verified · Meal rescued!"
        }
    }

    public func stepMicroLabel(isThai: Bool) -> String {
        switch self {
        case .orderReceived: return isThai ? "รับจอง" : "Order"
        case .preparingInKitchen: return isThai ? "เตรียม" : "Prep"
        case .safetyCheckedAndPacked: return isThai ? "ตรวจ" : "Safety"
        case .readyAtCounter: return isThai ? "พร้อมรับ" : "Ready"
        case .handedOver: return isThai ? "ส่งมอบ" : "QR"
        }
    }

    public var nextStage: FoodLoopPickupActivityStage? {
        FoodLoopPickupActivityStage(rawValue: rawValue + 1)
    }
}

/// Terminal or live reservation status for the Live Activity banner.
public enum FoodLoopPickupActivityStatus: String, Codable, Hashable, Sendable {
    case active = "active"
    case pickedUp = "picked_up"
    case cancelled = "cancelled"
    case expired = "expired"
}

/// Shared Zero-PII payload for FoodLoop's native iOS Lock Screen & Dynamic Island Live Activity.
/// Strictly excludes personal identity (no email, phone, full name) and excludes raw single-use QR secret tokens.
public struct FoodLoopPickupActivityAttributes: Hashable, Sendable {
    public struct ContentState: Codable, Hashable, Sendable {
        public var stageRawValue: Int
        public var statusRawValue: String
        public var listingTitle: String
        public var providerName: String
        public var pickupInstructions: String
        public var etaMinutes: Int?
        public var languageCode: String
        public var updatedAt: Date

        public init(
            stageRawValue: Int,
            statusRawValue: String = FoodLoopPickupActivityStatus.active.rawValue,
            listingTitle: String,
            providerName: String,
            pickupInstructions: String,
            etaMinutes: Int? = nil,
            languageCode: String = "th",
            updatedAt: Date = Date()
        ) {
            self.stageRawValue = max(0, min(4, stageRawValue))
            self.statusRawValue = statusRawValue
            self.listingTitle = listingTitle
            self.providerName = providerName
            self.pickupInstructions = pickupInstructions
            self.etaMinutes = etaMinutes
            self.languageCode = languageCode
            self.updatedAt = updatedAt
        }

        public var stage: FoodLoopPickupActivityStage {
            FoodLoopPickupActivityStage(rawValue: stageRawValue) ?? .orderReceived
        }

        public var status: FoodLoopPickupActivityStatus {
            FoodLoopPickupActivityStatus(rawValue: statusRawValue) ?? .active
        }

        public var isThai: Bool {
            languageCode != "en"
        }

        public var isCompleted: Bool {
            status == .pickedUp || stage == .handedOver
        }

        public var isCancelledOrExpired: Bool {
            status == .cancelled || status == .expired
        }

        public var progressFraction: Double {
            if isCompleted { return 1.0 }
            return stage.progressFraction
        }

        public func formattedETA() -> String? {
            guard let etaMinutes, etaMinutes > 0 else { return nil }
            return isThai ? "เดิน ~\(etaMinutes) นาที" : "~\(etaMinutes) min walk"
        }
    }

    public let reservationId: String
    public let referenceCode: String
    public let quantity: Int
    public let isFreeMeal: Bool
    public let pickupStartAt: Date
    public let pickupEndAt: Date

    public init(
        reservationId: String,
        referenceCode: String,
        quantity: Int,
        isFreeMeal: Bool,
        pickupStartAt: Date,
        pickupEndAt: Date
    ) {
        self.reservationId = reservationId
        self.referenceCode = referenceCode
        self.quantity = max(1, quantity)
        self.isFreeMeal = isFreeMeal
        self.pickupStartAt = pickupStartAt
        self.pickupEndAt = pickupEndAt
    }

    /// Compact counter reference code for tight Lock Screen & Dynamic Island headers (e.g. `#FL20261123-C3B0` -> `FL-C3B0`).
    public var shortReferenceCode: String {
        let trimmed = referenceCode.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count <= 9 { return trimmed }
        if let suffix = trimmed.split(separator: "-").last, !suffix.isEmpty {
            return "FL-\(suffix)"
        }
        return String(trimmed.suffix(7))
    }

    /// Deep-link URL opening directly to this booking's Offline Single-Use QR Pass inside FoodLoop.
    public var deepLinkURL: URL {
        var components = URLComponents()
        components.scheme = "foodloop"
        components.host = "pickup-pass"
        components.queryItems = [
            URLQueryItem(name: "reservationId", value: reservationId)
        ]
        return components.url ?? URL(string: "foodloop://pickup-pass")!
    }

    /// Safe countdown range guaranteed to have `lowerBound <= upperBound` for SwiftUI `Text(timerInterval:countsDown:)`.
    public func safeCountdownRange(referenceDate: Date = Date()) -> ClosedRange<Date>? {
        guard pickupEndAt > referenceDate else { return nil }
        let start = min(referenceDate, pickupEndAt.addingTimeInterval(-1))
        guard start < pickupEndAt else { return nil }
        return start...pickupEndAt
    }

    public func isUrgentWindow(referenceDate: Date = Date()) -> Bool {
        let remaining = pickupEndAt.timeIntervalSince(referenceDate)
        return remaining > 0 && remaining <= 15 * 60
    }
}

#if canImport(ActivityKit)
extension FoodLoopPickupActivityAttributes: ActivityAttributes {}
#endif
