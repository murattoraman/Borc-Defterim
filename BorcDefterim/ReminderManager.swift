//
//  ReminderManager.swift
//  BorcDefterim
//
//  Yaklaşan ödenmemiş borçlar için yerel bildirim (hatırlatıcı) planlar.
//  Bildirimler cihazda üretilir; hiçbir veri dışarı gönderilmez.
//

import Foundation
import UserNotifications

/// Hatırlatıcı ayarları (@AppStorage anahtarları ve varsayılanlar)
enum ReminderSettings {
    static let enabledKey = "reminderEnabled"
    static let daysBeforeKey = "reminderDaysBefore"
    static let alsoOnDueDayKey = "reminderAlsoOnDueDay"
    /// Gün içindeki saat, gece yarısından itibaren dakika (09:00 = 540)
    static let timeKey = "reminderMinutesOfDay"

    static let defaultDaysBefore = 1
    static let defaultMinutesOfDay = 9 * 60
    static let daysBeforeOptions = [0, 1, 2, 3, 5, 7]
}

/// Planlama için borcun gerekli alanları (SwiftData nesnesinden bağımsız)
struct ReminderDebt {
    let name: String
    let amount: Double
    let dueDate: Date
}

/// Planlanacak tek bir bildirim
struct PlannedReminder: Equatable {
    let id: String
    let fireDate: Date
    let title: String
    let body: String
}

enum ReminderManager {
    /// iOS bir uygulama için en fazla 64 bekleyen bildirim tutar; pay bırakılır
    static let maxPending = 60
    private static let idPrefix = "debt-reminder-"

    // MARK: - Planlama (saf mantık)

    static func plan(debts: [ReminderDebt],
                     daysBefore: Int,
                     alsoOnDueDay: Bool,
                     minutesOfDay: Int,
                     language: AppLanguage,
                     now: Date = Date(),
                     calendar: Calendar = .current) -> [PlannedReminder] {
        // Aynı gün vadesi dolan borçlar tek bildirimde toplanır
        let byDay = Dictionary(grouping: debts) { calendar.startOfDay(for: $0.dueDate) }

        var offsets = [daysBefore]
        if alsoOnDueDay && daysBefore > 0 { offsets.append(0) }

        var reminders: [PlannedReminder] = []
        for (day, dayDebts) in byDay {
            for offset in offsets {
                guard let reminderDay = calendar.date(byAdding: .day, value: -offset, to: day),
                      let fireDate = calendar.date(byAdding: .minute, value: minutesOfDay, to: reminderDay),
                      fireDate > now else { continue }

                let sorted = dayDebts.sorted { $0.amount > $1.amount }
                let text = content(for: sorted, dueDay: day, offset: offset, language: language)
                let dayKey = day.formatted(.iso8601.year().month().day())
                reminders.append(PlannedReminder(
                    id: "\(idPrefix)\(dayKey)-\(offset)",
                    fireDate: fireDate,
                    title: text.title,
                    body: text.body
                ))
            }
        }
        return Array(reminders.sorted { $0.fireDate < $1.fireDate }.prefix(maxPending))
    }

    private static func content(for debts: [ReminderDebt], dueDay: Date, offset: Int,
                                language: AppLanguage) -> (title: String, body: String) {
        let total = debts.reduce(0) { $0 + $1.amount }
        let totalText = total.formatted(.currency(code: "TRY").locale(language.locale))
        let dateText = dueDay.formatted(.dateTime.day().month(.wide).locale(language.locale))

        let when: String
        switch offset {
        case 0: when = language.t("bugün son gün", "due today")
        case 1: when = language.t("yarın (\(dateText))", "tomorrow (\(dateText))")
        default: when = language.t("\(offset) gün sonra (\(dateText))", "in \(offset) days (\(dateText))")
        }

        if debts.count == 1, let debt = debts.first {
            let title = offset == 0
                ? language.t("Bugün ödeme günü: \(debt.name)", "Payment due today: \(debt.name)")
                : language.t("Yaklaşan ödeme: \(debt.name)", "Upcoming payment: \(debt.name)")
            return (title, "\(totalText) · \(when)")
        }

        let names = debts.prefix(3).map(\.name).joined(separator: ", ")
        let extra = debts.count > 3 ? " +\(debts.count - 3)" : ""
        let title = offset == 0
            ? language.t("Bugün \(debts.count) ödeme var", "\(debts.count) payments due today")
            : language.t("\(debts.count) ödeme yaklaşıyor", "\(debts.count) payments coming up")
        let body = language.t("\(names)\(extra) · toplam \(totalText) · \(when)",
                              "\(names)\(extra) · total \(totalText) · \(when)")
        return (title, body)
    }

    // MARK: - Bildirim merkezi

    /// Eski hatırlatıcıları siler, açıksa yenilerini planlar
    static func reschedule(debts: [ReminderDebt], enabled: Bool, daysBefore: Int,
                           alsoOnDueDay: Bool, minutesOfDay: Int, language: AppLanguage) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(
            withIdentifiers: pending.map(\.identifier).filter { $0.hasPrefix(idPrefix) }
        )

        guard enabled else { return }
        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional || status == .ephemeral else { return }

        let reminders = plan(debts: debts, daysBefore: daysBefore, alsoOnDueDay: alsoOnDueDay,
                             minutesOfDay: minutesOfDay, language: language)
        for reminder in reminders {
            let content = UNMutableNotificationContent()
            content.title = reminder.title
            content.body = reminder.body
            content.sound = .default
            content.threadIdentifier = "debt-reminders"

            let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute],
                                                             from: reminder.fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: reminder.id, content: content, trigger: trigger))
        }
    }

    /// Bildirim izni ister; verildiyse true döner
    static func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// Ayarlardaki "Test Bildirimi" için birkaç saniye sonra örnek bildirim
    static func sendTest(language: AppLanguage) async {
        let content = UNMutableNotificationContent()
        content.title = language.t("Borç Defterim hatırlatıcısı", "Debt Book reminder")
        content.body = language.t("Hatırlatıcılar çalışıyor. Yaklaşan ödemeler böyle bildirilecek.",
                                  "Reminders are working. Upcoming payments will appear like this.")
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        try? await UNUserNotificationCenter.current()
            .add(UNNotificationRequest(identifier: "reminder-test", content: content, trigger: trigger))
    }
}

/// Uygulama açıkken de bildirimin banner olarak görünmesini sağlar
final class ReminderNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = ReminderNotificationDelegate()

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
