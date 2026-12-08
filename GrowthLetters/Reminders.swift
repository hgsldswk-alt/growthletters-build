import Foundation
import UserNotifications

actor Reminders {
    static let prefix = "growthletters.open."
    private var revision = 0

    func permission() async throws -> Bool {
        if Launch.uiTesting { return !Launch.args.contains("-notification-denied") }
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: return true
        case .notDetermined: return try await center.requestAuthorization(options: [.alert, .sound])
        default: return false
        }
    }

    func sync(_ reminders: [UUID: OpeningReminder], primary: UUID, entitlement: Entitlement, now: Date = .now) async -> Bool {
        guard !Launch.uiTesting else { return true }
        revision += 1
        let version = revision
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        let old = await center.pendingNotificationRequests()
        guard version == revision else { return true }
        let unlimited = Launch.isFree || entitlement.purchasedPro
        let legacy = entitlement.hasPro(at: now) && !unlimited
        let eligible = reminders.flatMap { id, reminder -> [(id: UUID, lead: Int, delivery: Date)] in
            guard reminder.enabled else { return [] }
            let leads = (reminder.earlyDays ?? []).intersection(OpeningReminder.allowedLeadDays).union([0])
            return leads.compactMap { lead in
                let delivery = reminder.delivery(earlyBy: lead)
                let basic = id == primary && lead == 0
                let preview = id == primary && reminder.previewedAdvance == true
                guard delivery > now, unlimited || basic || preview || (legacy && delivery < entitlement.trialEnd) else { return nil }
                return (id, lead, delivery)
            }
        }.sorted { $0.delivery < $1.delivery }.prefix(60)
        let existing = old.filter { $0.identifier.hasPrefix(Self.prefix) }
        let allowed = [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus)
        let desired = allowed ? Array(eligible) : []
        let keep = Set(desired.map { Self.identifier($0.id, lead: $0.lead) })
        center.removePendingNotificationRequests(withIdentifiers: existing.map(\.identifier).filter { !keep.contains($0) })
        for (id, lead, delivery) in desired {
            guard version == revision else { return true }
            let key = Self.identifier(id, lead: lead)
            let components = CivilDay.calendar().dateComponents([.year, .month, .day, .hour], from: delivery)
            if existing.contains(where: { $0.identifier == key && ($0.trigger as? UNCalendarNotificationTrigger)?.dateComponents == components }) {
                continue
            }
            let content = UNMutableNotificationContent()
            content.title = L.t("notification.title")
            content.body = L.t("notification.body")
            content.sound = .default
            content.userInfo = ["child": id.uuidString]
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            do { try await center.add(UNNotificationRequest(identifier: key, content: content, trigger: trigger)) }
            catch { if version == revision { return false } }
        }
        return true
    }

    private static func identifier(_ id: UUID, lead: Int) -> String {
        prefix + id.uuidString + (lead == 0 ? "" : ".\(lead)")
    }
}

final class ReminderDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let opened = Notification.Name("GrowthLetters.OpenReminder")

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        if let id = response.notification.request.content.userInfo["child"] as? String {
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: Self.opened, object: id)
            }
        }
        completionHandler()
    }
}
