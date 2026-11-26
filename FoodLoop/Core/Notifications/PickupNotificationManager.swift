import Foundation
import Observation
import UserNotifications

// MARK: - Zero-PII Local Pickup Reminder & Alert Manager (UNUserNotificationCenter)

public struct ScheduledPickupReminderSummary: Equatable, Sendable {
    public let reservationId: String
    public let scheduledCount: Int
    public let urgentReminderDate: Date?
    public let authorizationGranted: Bool
}

@MainActor
@Observable
public final class PickupNotificationManager {
    public static let shared = PickupNotificationManager()

    private enum StatusNoteKind {
        case permissionDenied
        case reminderScheduled
    }

    public private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    public private(set) var activeReminderReservationIds: Set<String> = []
    private var statusNoteKind: StatusNoteKind?

    public var lastStatusNote: String? {
        switch statusNoteKind {
        case .permissionDenied:
            return FL.t(
                "กรุณาเปิดสิทธิ์การแจ้งเตือนใน การตั้งค่า > FoodLoop",
                "Please enable notifications in Settings > FoodLoop"
            )
        case .reminderScheduled:
            return FL.t(
                "ตั้งเตือนก่อนปิดรับ 15 นาทีเรียบร้อยแล้ว",
                "15-minute pickup reminder scheduled"
            )
        case nil:
            return nil
        }
    }

    private let defaults: UserDefaults
    private let storageKey = "foodloop.pickup.reminder.ids.v1"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.stringArray(forKey: storageKey) ?? []
        self.activeReminderReservationIds = Set(saved)
    }

    public var isAuthorized: Bool {
        authorizationStatus == .authorized || authorizationStatus == .provisional || authorizationStatus == .ephemeral
    }

    public func hasActiveReminder(forReservationId id: String) -> Bool {
        activeReminderReservationIds.contains(id)
    }

    /// Safe check so unit tests running without an app bundle ID never crash UNUserNotificationCenter.
    private var canAccessNotificationCenter: Bool {
        Bundle.main.bundleIdentifier != nil && !ProcessInfo.processInfo.environment.keys.contains("XCTestConfigurationFilePath")
    }

    public func refreshAuthorizationStatus() async {
        guard canAccessNotificationCenter else { return }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        authorizationStatus = settings.authorizationStatus
    }

    @discardableResult
    public func requestPermissionIfNeeded() async -> Bool {
        guard canAccessNotificationCenter else { return false }
        await refreshAuthorizationStatus()
        if isAuthorized { return true }
        if authorizationStatus == .denied {
            statusNoteKind = .permissionDenied
            return false
        }
        do {
            let granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])
            await refreshAuthorizationStatus()
            return granted
        } catch {
            return false
        }
    }

    /// Schedules real local iOS pickup reminders (pickup start + 15-minute urgent warning before cutoff).
    /// Contains ZERO personal/PII data in the notification payload.
    @discardableResult
    public func schedulePickupReminders(
        for reservation: Reservation,
        requestPermission: Bool = false,
        now: Date = Date()
    ) async -> ScheduledPickupReminderSummary {
        var granted = isAuthorized
        if canAccessNotificationCenter {
            if requestPermission {
                granted = await requestPermissionIfNeeded()
            } else {
                await refreshAuthorizationStatus()
                granted = isAuthorized
            }
        }

        let urgentDate = reservation.pickupEndAt.addingTimeInterval(-15 * 60)
        var scheduledCount = 0

        if canAccessNotificationCenter && granted {
            let center = UNUserNotificationCenter.current()
            center.removePendingNotificationRequests(withIdentifiers: requestIdentifiers(for: reservation.id))

            // 1. Pickup Window Opening Reminder (if still in the future by > 90s)
            if reservation.pickupStartAt.timeIntervalSince(now) > 90 {
                let startContent = UNMutableNotificationContent()
                startContent.title = FL.t("ถึงเวลารับอาหารแล้ว! 🌿", "Pickup Window Open! 🌿")
                startContent.body = FL.t(
                    "\(reservation.listingTitle) ที่ \(reservation.providerName) เปิดให้แสดง QR รับอาหารแล้ว (รหัส \(reservation.referenceCode))",
                    "\(FL.listingTitle(reservation.listingTitle)) at \(FL.providerName(reservation.providerName)) is ready for QR pickup (Ref \(reservation.referenceCode))."
                )
                startContent.sound = .default

                let interval = reservation.pickupStartAt.timeIntervalSince(now)
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(5, interval), repeats: false)
                let req = UNNotificationRequest(
                    identifier: startIdentifier(for: reservation.id),
                    content: startContent,
                    trigger: trigger
                )
                try? await center.add(req)
                scheduledCount += 1
            }

            // 2. Urgent 15-Minute Pickup Deadline Reminder
            if urgentDate.timeIntervalSince(now) > 30 {
                let urgentContent = UNMutableNotificationContent()
                urgentContent.title = FL.t("เหลือเวลาอีก 15 นาทีก่อนปิดรับ! ⏰", "15 Minutes Left for Pickup! ⏰")
                urgentContent.body = FL.t(
                    "รีบไปรับ \(reservation.listingTitle) ที่ \(reservation.providerName) ก่อน \(FL.timeString(reservation.pickupEndAt))",
                    "Pick up \(FL.listingTitle(reservation.listingTitle)) at \(FL.providerName(reservation.providerName)) before \(FL.timeString(reservation.pickupEndAt))."
                )
                urgentContent.sound = .default

                let interval = urgentDate.timeIntervalSince(now)
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(5, interval), repeats: false)
                let req = UNNotificationRequest(
                    identifier: urgentIdentifier(for: reservation.id),
                    content: urgentContent,
                    trigger: trigger
                )
                try? await center.add(req)
                scheduledCount += 1
            } else if reservation.pickupEndAt.timeIntervalSince(now) > 60 {
                // If user booked within the final 15 minutes, gently remind after 60s
                let soonContent = UNMutableNotificationContent()
                soonContent.title = FL.t("อย่าลืมไปรับอาหารที่จองไว้ 🌿", "Don't Forget Your Pickup 🌿")
                soonContent.body = FL.t(
                    "\(reservation.providerName) รอส่งมอบ \(reservation.listingTitle) ถึง \(FL.timeString(reservation.pickupEndAt))",
                    "\(FL.providerName(reservation.providerName)) is holding \(FL.listingTitle(reservation.listingTitle)) until \(FL.timeString(reservation.pickupEndAt))."
                )
                soonContent.sound = .default

                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 60, repeats: false)
                let req = UNNotificationRequest(
                    identifier: urgentIdentifier(for: reservation.id),
                    content: soonContent,
                    trigger: trigger
                )
                try? await center.add(req)
                scheduledCount += 1
            }
        }

        if granted || !canAccessNotificationCenter {
            activeReminderReservationIds.insert(reservation.id)
            persistIds()
            statusNoteKind = .reminderScheduled
        }

        return ScheduledPickupReminderSummary(
            reservationId: reservation.id,
            scheduledCount: scheduledCount,
            urgentReminderDate: urgentDate > now ? urgentDate : nil,
            authorizationGranted: granted
        )
    }

    /// Cancels all pending reminders when a reservation is cancelled or picked up.
    public func cancelReminders(forReservationId id: String) {
        if canAccessNotificationCenter {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: requestIdentifiers(for: id))
        }
        activeReminderReservationIds.remove(id)
        persistIds()
    }

    /// Schedules a quick 3-second local notification banner so recipients can test real alerts immediately.
    public func sendInstantReadyPreviewAlert(for reservation: Reservation) async -> Bool {
        guard canAccessNotificationCenter else { return false }
        let granted = await requestPermissionIfNeeded()
        guard granted else { return false }

        let content = UNMutableNotificationContent()
        content.title = FL.t("อาหารพร้อมรับที่เคาน์เตอร์แล้ว! 🛍️", "Order Ready at Counter! 🛍️")
        content.body = FL.t(
            "\(reservation.providerName) แพ็ก \(reservation.listingTitle) เสร็จแล้ว แสดง QR \(reservation.referenceCode) เพื่อรับอาหารได้เลย",
            "\(FL.providerName(reservation.providerName)) packed \(FL.listingTitle(reservation.listingTitle)). Show QR \(reservation.referenceCode) at the counter."
        )
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 3, repeats: false)
        let req = UNNotificationRequest(
            identifier: "foodloop.pickup.ready.\(reservation.id)",
            content: content,
            trigger: trigger
        )
        try? await UNUserNotificationCenter.current().add(req)
        return true
    }

    /// Sends an instant Zero-PII Waitlist Rescue Alert when a sold-out meal regains stock via release or no-show relist.
    @discardableResult
    public func sendWaitlistRescueAlert(
        listingId: String,
        listingTitle: String,
        providerName: String
    ) async -> Bool {
        guard canAccessNotificationCenter else { return true }
        let granted = await requestPermissionIfNeeded()
        guard granted else { return false }

        let content = UNMutableNotificationContent()
        content.title = FL.t("มีอาหารหลุดจองพร้อมรับแล้ว! 🌿", "A Waitlisted Meal Just Opened! 🌿")
        content.body = FL.t(
            "\(listingTitle) ที่ \(providerName) มีสิทธิ์ว่างกลับเข้ามาแล้ว รีบจองก่อนหมด!",
            "\(FL.listingTitle(listingTitle)) at \(FL.providerName(providerName)) was just released — claim it before it's gone!"
        )
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
        let req = UNNotificationRequest(
            identifier: "foodloop.waitlist.\(listingId)",
            content: content,
            trigger: trigger
        )
        try? await UNUserNotificationCenter.current().add(req)
        return true
    }

    /// Sends an instant Zero-PII Fresh Drop alert when a followed partner store publishes surplus food.
    @discardableResult
    public func sendFollowedStoreDropAlert(
        providerId: String,
        providerName: String,
        listingTitle: String
    ) async -> Bool {
        guard canAccessNotificationCenter else { return true }
        let granted = await requestPermissionIfNeeded()
        guard granted else { return false }

        let content = UNMutableNotificationContent()
        content.title = FL.t("ร้านที่ติดตามลงอาหารใหม่แล้ว 🛍️", "Fresh Drop from a Followed Store 🛍️")
        content.body = FL.t(
            "\(providerName) เพิ่งลง \"\(listingTitle)\" พร้อมเปิดจองรับหน้าร้านแล้ว",
            "\(FL.providerName(providerName)) just posted \"\(FL.listingTitle(listingTitle))\" for pickup."
        )
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
        let req = UNNotificationRequest(
            identifier: "foodloop.store.drop.\(providerId)",
            content: content,
            trigger: trigger
        )
        try? await UNUserNotificationCenter.current().add(req)
        return true
    }

    /// Schedules Smart "Leave Now" departure reminder + Proactive Late-Risk Release check-in alert (Zero-PII).
    @discardableResult
    public func scheduleSmartDepartureAndLateCheckAlerts(
        for reservation: Reservation,
        plan: SmartLeaveNowPlan,
        requestPermission: Bool = false,
        now: Date = Date()
    ) async -> Int {
        guard reservation.status == .confirmed else { return 0 }
        var granted = isAuthorized
        if canAccessNotificationCenter {
            if requestPermission {
                granted = await requestPermissionIfNeeded()
            } else {
                await refreshAuthorizationStatus()
                granted = isAuthorized
            }
        }

        var count = 0
        if canAccessNotificationCenter && granted {
            let center = UNUserNotificationCenter.current()
            center.removePendingNotificationRequests(withIdentifiers: [
                leaveNowIdentifier(for: reservation.id),
                lateCheckIdentifier(for: reservation.id)
            ])

            if let leaveDate = plan.leaveNowAlertDate, leaveDate.timeIntervalSince(now) > 30 {
                let content = UNMutableNotificationContent()
                content.title = FL.t("ถึงเวลาออกเดินทางไปรับอาหารแล้ว 🌿", "Time to Leave for Pickup 🌿")
                content.body = FL.t(
                    "ออกเดินทางตอนนี้ (~ \(plan.travelMinutes) นาที) เพื่อไปรับ \(reservation.listingTitle) ที่ \(reservation.providerName) พอดีเวลา",
                    "Leave now (~\(plan.travelMinutes) min) to collect \(FL.listingTitle(reservation.listingTitle)) at \(FL.providerName(reservation.providerName)) right on time."
                )
                content.sound = .default
                let trigger = UNTimeIntervalNotificationTrigger(
                    timeInterval: max(5, leaveDate.timeIntervalSince(now)),
                    repeats: false
                )
                try? await center.add(
                    UNNotificationRequest(
                        identifier: leaveNowIdentifier(for: reservation.id),
                        content: content,
                        trigger: trigger
                    )
                )
                count += 1
            }

            if let lateDate = plan.proactiveLateCheckAlertDate, lateDate.timeIntervalSince(now) > 30 {
                let content = UNMutableNotificationContent()
                content.title = FL.t("ยังมารับอาหารทันไหม? ⏰", "Still Making It for Pickup? ⏰")
                content.body = FL.t(
                    "ใกล้หมดเวลารับ \(reservation.listingTitle) แล้ว หากติดธุระ กดปล่อยสิทธิ์ให้คนใกล้ร้านรับแทนได้ทันทีเพื่อลดอาหารเหลือทิ้ง",
                    "Pickup for \(FL.listingTitle(reservation.listingTitle)) closes soon. Running late? Tap to release it so someone nearby can rescue it."
                )
                content.sound = .default
                let trigger = UNTimeIntervalNotificationTrigger(
                    timeInterval: max(5, lateDate.timeIntervalSince(now)),
                    repeats: false
                )
                try? await center.add(
                    UNNotificationRequest(
                        identifier: lateCheckIdentifier(for: reservation.id),
                        content: content,
                        trigger: trigger
                    )
                )
                count += 1
            }
        } else if !canAccessNotificationCenter {
            if plan.leaveNowAlertDate != nil { count += 1 }
            if plan.proactiveLateCheckAlertDate != nil { count += 1 }
        }

        if count > 0 {
            activeReminderReservationIds.insert(reservation.id)
            persistIds()
        }
        return count
    }

    private func startIdentifier(for id: String) -> String { "foodloop.pickup.start.\(id)" }
    private func urgentIdentifier(for id: String) -> String { "foodloop.pickup.urgent.\(id)" }
    private func leaveNowIdentifier(for id: String) -> String { "foodloop.pickup.leavenow.\(id)" }
    private func lateCheckIdentifier(for id: String) -> String { "foodloop.pickup.latecheck.\(id)" }
    private func requestIdentifiers(for id: String) -> [String] {
        [
            startIdentifier(for: id),
            urgentIdentifier(for: id),
            leaveNowIdentifier(for: id),
            lateCheckIdentifier(for: id),
            "foodloop.pickup.ready.\(id)"
        ]
    }

    private func persistIds() {
        defaults.set(Array(activeReminderReservationIds).sorted(), forKey: storageKey)
    }
}
