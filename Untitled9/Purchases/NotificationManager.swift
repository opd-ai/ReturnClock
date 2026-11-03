//
//  NotificationManager.swift
//  ReturnClock
//

import Foundation
import UserNotifications

enum NotificationManager {
    static let center = UNUserNotificationCenter.current()

    static func requestPermissionIfNeeded() async {
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus != .authorized,
              settings.authorizationStatus != .provisional,
              settings.authorizationStatus != .ephemeral else { return }
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
    }

    private static func identifier(for purchase: Purchase) -> String {
        "returnclock.reminder.\(purchase.persistentModelID.hashValue)"
    }

    static func scheduleReminder(for purchase: Purchase) {
        cancelReminder(for: purchase)

        let calendar = Calendar.current
        guard let fireDate = calendar.date(byAdding: .day, value: -purchase.reminderDaysBefore, to: purchase.deadline) else { return }
        let clamped = max(fireDate, Date().addingTimeInterval(60))

        var components = calendar.dateComponents([.year, .month, .day], from: clamped)
        components.hour = 9
        components.minute = 0

        let content = UNMutableNotificationContent()
        content.title = "Return window closing"
        let days = max(purchase.reminderDaysBefore, 0)
        content.body = days == 0
            ? "Today is the last day to return \(purchase.name) from \(purchase.store)."
            : "\(purchase.name) from \(purchase.store) must be returned or claimed in \(days) day\(days == 1 ? "" : "s")."
        content.sound = .default

        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: identifier(for: purchase), content: content, trigger: trigger)
        center.add(request)
    }

    static func cancelReminder(for purchase: Purchase) {
        center.removePendingNotificationRequests(withIdentifiers: [identifier(for: purchase)])
    }
}
