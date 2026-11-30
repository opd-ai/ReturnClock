//
//  NotificationManager.swift
//  ReturnClock
//

import Foundation
import SwiftData
import UserNotifications

/// The lead times the app offers, counted in days before the return deadline.
enum ReminderLeadTime {
    static let options = [1, 3, 7, 14]
    static let defaultValue = 3
    static let defaultsKey = "returnClockDefaultReminderLeadDays"

    static func label(for days: Int) -> String {
        days == 1 ? "1 day before" : "\(days) days before"
    }

    /// The lead time new purchases start with, from the setting the user picked.
    static var currentDefault: Int {
        let stored = UserDefaults.standard.object(forKey: defaultsKey) as? Int ?? defaultValue
        return options.contains(stored) ? stored : defaultValue
    }
}

/// How many days after an item goes back the app chases the store for the money.
enum RefundChaseSetting {
    static let options = [7, 14, 21, 30]
    static let defaultValue = 14
    static let defaultsKey = "returnClockRefundChaseDays"

    static func label(for days: Int) -> String {
        days == 1 ? "1 day" : "\(days) days"
    }

    /// The delay a freshly stamped return takes, from the setting the user picked.
    static var currentDefault: Int {
        let stored = UserDefaults.standard.object(forKey: defaultsKey) as? Int ?? defaultValue
        return options.contains(stored) ? stored : defaultValue
    }
}

/// The once-a-week digest: whether the user turned it on and which weekday morning it goes out.
enum WeeklyDigestSetting {
    /// The mornings the picker offers, in Calendar's numbering (1 is Sunday), starting with Monday.
    static let weekdayOptions = [2, 3, 4, 5, 6, 7, 1]
    static let defaultWeekday = 2
    static let hour = 9
    static let defaultsKey = "returnClockWeeklyDigestEnabled"
    static let weekdayKey = "returnClockWeeklyDigestWeekday"

    /// The weekday's name as the user's calendar spells it, e.g. "Monday".
    static func label(for weekday: Int) -> String {
        let symbols = Calendar.current.weekdaySymbols
        let index = min(max(weekday, 1), 7) - 1
        return symbols[index]
    }

    /// Whether the digest is on, from the switch in Settings.
    static var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: defaultsKey)
    }

    /// The morning the digest goes out, from the picker in Settings.
    static var weekday: Int {
        let stored = UserDefaults.standard.object(forKey: weekdayKey) as? Int ?? defaultWeekday
        return weekdayOptions.contains(stored) ? stored : defaultWeekday
    }
}

/// The buttons every return reminder carries, so it can be answered from the lock screen.
enum ReminderAction: String {
    case markKept = "returnclock.action.markKept"
    case markReturned = "returnclock.action.markReturned"
    case snoozeOneDay = "returnclock.action.snoozeOneDay"
}

/// The buttons a refund chase carries: the money came back, or the alert moves a week on.
enum RefundChaseAction: String {
    case refundReceived = "returnclock.action.refundReceived"
    case snoozeOneWeek = "returnclock.action.snoozeOneWeek"
}

enum NotificationManager {
    static let center = UNUserNotificationCenter.current()

    /// The category every return reminder belongs to.
    static let categoryIdentifier = "returnclock.reminder.category"

    /// The category a refund chase belongs to, with its own two actions.
    static let refundCategoryIdentifier = "returnclock.chase.category"

    /// The key under which a reminder carries the token of the purchase it is about.
    static let purchaseTokenKey = "returnclock.purchaseToken"

    private static let identifierPrefix = "returnclock.reminder."
    private static let refundIdentifierPrefix = "returnclock.chase."
    private static let warrantyIdentifierPrefix = "returnclock.warranty."
    private static let digestIdentifierPrefix = "returnclock.digest."
    private static let fireHour = 9

    // MARK: - Registration

    /// Registers the reminder and chase categories, with their actions, for the lock screen. Called once at launch.
    static func registerCategory() {
        let kept = UNNotificationAction(
            identifier: ReminderAction.markKept.rawValue,
            title: "Mark Kept",
            options: []
        )
        let returned = UNNotificationAction(
            identifier: ReminderAction.markReturned.rawValue,
            title: "Mark Returned",
            options: []
        )
        let snoozed = UNNotificationAction(
            identifier: ReminderAction.snoozeOneDay.rawValue,
            title: "Snooze 1 Day",
            options: []
        )

        let category = UNNotificationCategory(
            identifier: categoryIdentifier,
            actions: [kept, returned, snoozed],
            intentIdentifiers: [],
            options: []
        )

        let refundReceived = UNNotificationAction(
            identifier: RefundChaseAction.refundReceived.rawValue,
            title: "Refund Received",
            options: []
        )
        let snoozeWeek = UNNotificationAction(
            identifier: RefundChaseAction.snoozeOneWeek.rawValue,
            title: "Snooze 1 Week",
            options: []
        )

        let refundCategory = UNNotificationCategory(
            identifier: refundCategoryIdentifier,
            actions: [refundReceived, snoozeWeek],
            intentIdentifiers: [],
            options: []
        )

        center.setNotificationCategories([category, refundCategory])
    }

    static func requestPermissionIfNeeded() async {
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus != .authorized,
              settings.authorizationStatus != .provisional,
              settings.authorizationStatus != .ephemeral else { return }
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
    }

    static func canDeliverNotifications() async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        default:
            return false
        }
    }

    // MARK: - Scheduling

    private static func identifier(for purchase: Purchase) -> String {
        identifierPrefix + purchase.stableReminderToken
    }

    /// The morning a purchase's reminder fires: 9:00 on the day that is `reminderDaysBefore` days before the deadline.
    ///
    /// When that morning has already gone, the next morning that still falls on or before the deadline is used, so a
    /// deadline edited close to its window still leaves the user a reminder. Nil when there is nothing left to schedule.
    static func fireDate(for purchase: Purchase, now: Date = Date()) -> Date? {
        let calendar = Calendar.current
        let deadlineDay = calendar.startOfDay(for: purchase.deadline)
        let lead = max(purchase.reminderDaysBefore, 0)
        guard var day = calendar.date(byAdding: .day, value: -lead, to: deadlineDay) else { return nil }
        let earliest = now.addingTimeInterval(60)

        while day <= deadlineDay {
            if let fire = calendar.date(bySettingHour: fireHour, minute: 0, second: 0, of: day), fire > earliest {
                return fire
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
            day = next
        }
        return nil
    }

    /// Whether a purchase still needs a reminder: a kept one, or one already on its way back, does not.
    static func needsReminder(_ purchase: Purchase) -> Bool {
        switch purchase.status {
        case .keep, .returning:
            return false
        case .decide, .warranty:
            return true
        }
    }

    /// The morning a snoozed reminder lands on: 9:00 the day after `now`.
    static func snoozeFireDate(now: Date = Date()) -> Date? {
        let calendar = Calendar.current
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) else {
            return nil
        }
        return calendar.date(bySettingHour: fireHour, minute: 0, second: 0, of: tomorrow)
    }

    /// True when the purchase's reminder was snoozed to a morning that is still ahead.
    static func isSnoozed(_ purchase: Purchase, now: Date = Date()) -> Bool {
        guard let snoozedUntil = purchase.snoozedUntil else { return false }
        return snoozedUntil > now
    }

    /// How many purchases still have a reminder coming: a morning ahead of them, or a snoozed alert still to arrive.
    static func pendingReminderCount(for purchases: [Purchase], now: Date = Date()) -> Int {
        purchases.reduce(0) { count, purchase in
            guard needsReminder(purchase) else { return count }
            if isSnoozed(purchase, now: now) {
                return count + 1
            }
            return fireDate(for: purchase, now: now) == nil ? count : count + 1
        }
    }

    /// Cancels any reminder already scheduled for the purchase and schedules a fresh one from its deadline and lead time.
    /// - Returns: true when a reminder is now scheduled.
    @discardableResult
    static func scheduleReminder(for purchase: Purchase) -> Bool {
        cancelReminder(for: purchase)
        purchase.snoozedUntil = nil
        guard needsReminder(purchase) else { return false }
        guard let fireDate = fireDate(for: purchase) else { return false }

        let calendar = Calendar.current
        let fireDay = calendar.startOfDay(for: fireDate)
        let deadlineDay = calendar.startOfDay(for: purchase.deadline)
        let daysBefore = calendar.dateComponents([.day], from: fireDay, to: deadlineDay).day ?? purchase.reminderDaysBefore

        let content = baseContent(for: purchase)
        content.title = "Return window closing"
        switch daysBefore {
        case ...0:
            content.body = "Today is the last day to return \(purchase.name) from \(purchase.store)."
        case 1:
            content.body = "\(purchase.name) from \(purchase.store) must be returned or claimed tomorrow."
        default:
            content.body = "\(purchase.name) from \(purchase.store) must be returned or claimed in \(daysBefore) days."
        }

        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: identifier(for: purchase), content: content, trigger: trigger)
        center.add(request)
        return true
    }

    /// Moves a reminder the user snoozed to the next morning, keeping its actions for when it comes back.
    /// - Returns: true when the follow-up alert is scheduled.
    @discardableResult
    static func snoozeReminder(for purchase: Purchase, now: Date = Date()) -> Bool {
        cancelReminder(for: purchase)
        guard needsReminder(purchase) else { return false }
        guard let fireDate = snoozeFireDate(now: now) else { return false }

        let content = baseContent(for: purchase)
        content.title = "Snoozed reminder"
        content.body = "Still deciding on \(purchase.name) from \(purchase.store)? The return deadline is \(purchase.deadline.formatted(date: .abbreviated, time: .omitted))."

        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: identifier(for: purchase), content: content, trigger: trigger)
        center.add(request)
        purchase.snoozedUntil = fireDate
        return true
    }

    /// Keeps a purchase's scheduled reminder in step with a status the user just picked in the app.
    static func syncReminderWithStatus(for purchase: Purchase) {
        if needsReminder(purchase) {
            scheduleReminder(for: purchase)
        } else {
            cancelReminder(for: purchase)
            purchase.snoozedUntil = nil
        }
        // A kept purchase loses its warranty alert too; anything else keeps the one it has.
        syncWarrantyReminder(for: purchase)
    }

    static func cancelReminder(for purchase: Purchase) {
        let ids = [identifier(for: purchase)]
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    // MARK: - Chasing a late refund

    /// Whether a purchase should be chased: it went back to the store and the money has not arrived.
    static func needsRefundChase(_ purchase: Purchase) -> Bool {
        purchase.status == .returning && purchase.returnedAt != nil && purchase.refundedAt == nil
    }

    private static func refundIdentifier(for purchase: Purchase) -> String {
        refundIdentifierPrefix + purchase.stableReminderToken
    }

    /// The morning a purchase's refund chase fires: 9:00 on the day `refundChaseDays` after it went back.
    ///
    /// A chase the user snoozed keeps the morning it was moved to. When the chase morning has already gone, the next
    /// morning is used instead, so a refund that has been out for a good while is still chased rather than never.
    static func refundChaseFireDate(for purchase: Purchase, now: Date = Date()) -> Date? {
        guard needsRefundChase(purchase) else { return nil }

        let calendar = Calendar.current
        let earliest = now.addingTimeInterval(60)

        if let snoozedUntil = purchase.refundChaseUntil, snoozedUntil > earliest {
            return snoozedUntil
        }

        guard let returnedAt = purchase.returnedAt,
              let chaseDay = calendar.date(
                  byAdding: .day,
                  value: max(purchase.refundChaseDays, 0),
                  to: calendar.startOfDay(for: returnedAt)
              ) else { return nil }

        if let fire = calendar.date(bySettingHour: fireHour, minute: 0, second: 0, of: chaseDay), fire > earliest {
            return fire
        }

        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) else {
            return nil
        }
        return calendar.date(bySettingHour: fireHour, minute: 0, second: 0, of: tomorrow)
    }

    /// How many refund chases are still coming.
    static func pendingRefundChaseCount(for purchases: [Purchase], now: Date = Date()) -> Int {
        purchases.reduce(0) { count, purchase in
            refundChaseFireDate(for: purchase, now: now) == nil ? count : count + 1
        }
    }

    /// Cancels any chase already scheduled for the purchase and schedules one from its sent-back day.
    /// - Returns: true when a chase is now scheduled.
    @discardableResult
    static func scheduleRefundChase(for purchase: Purchase, now: Date = Date()) -> Bool {
        cancelRefundChase(for: purchase)
        guard needsRefundChase(purchase) else {
            purchase.refundChaseUntil = nil
            return false
        }
        guard let fireDate = refundChaseFireDate(for: purchase, now: now) else { return false }

        let content = UNMutableNotificationContent()
        content.categoryIdentifier = refundCategoryIdentifier
        content.userInfo = [purchaseTokenKey: purchase.stableReminderToken]
        content.sound = .default
        content.title = "Refund still missing"
        content.body = refundChaseBody(for: purchase)

        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: refundIdentifier(for: purchase), content: content, trigger: trigger)
        center.add(request)
        return true
    }

    /// Moves a chased alert the user snoozed a week on, keeping its two actions for when it comes back.
    /// - Returns: true when the week-on alert is scheduled.
    @discardableResult
    static func snoozeRefundChase(for purchase: Purchase, now: Date = Date()) -> Bool {
        guard needsRefundChase(purchase) else {
            cancelRefundChase(for: purchase)
            purchase.refundChaseUntil = nil
            return false
        }

        let calendar = Calendar.current
        let base = refundChaseFireDate(for: purchase, now: now) ?? now
        guard let week = calendar.date(byAdding: .day, value: 7, to: max(base, now)),
              let morning = calendar.date(
                  bySettingHour: fireHour,
                  minute: 0,
                  second: 0,
                  of: calendar.startOfDay(for: week)
              ) else { return false }

        purchase.refundChaseUntil = morning
        return scheduleRefundChase(for: purchase, now: now)
    }

    /// Keeps a purchase's refund chase in step with the return progress the user just changed in the app.
    static func syncRefundChase(for purchase: Purchase) {
        if needsRefundChase(purchase) {
            scheduleRefundChase(for: purchase)
        } else {
            cancelRefundChase(for: purchase)
            purchase.refundChaseUntil = nil
        }
    }

    static func cancelRefundChase(for purchase: Purchase) {
        let ids = [refundIdentifier(for: purchase)]
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    /// The alert text: the item, the store it went back to and how long the money has been out.
    private static func refundChaseBody(for purchase: Purchase) -> String {
        let wait = purchase.refundWaitDays ?? 0
        let price = purchase.formattedPrice
        switch wait {
        case 0:
            return "\(purchase.name) from \(purchase.store) went back today and the \(price) refund hasn't arrived yet."
        case 1:
            return "\(purchase.name) from \(purchase.store) went back yesterday and the \(price) refund hasn't arrived yet."
        default:
            return "\(purchase.name) from \(purchase.store) went back \(wait) days ago and the \(price) refund hasn't arrived yet."
        }
    }

    // MARK: - A warranty running out

    /// Whether a purchase still needs its warranty alert: a warranty end is saved, the record is still on
    /// Home, and the user has not marked it kept.
    static func needsWarrantyReminder(_ purchase: Purchase) -> Bool {
        guard purchase.warrantyEnd != nil, !purchase.isArchived else { return false }
        return purchase.status != .keep
    }

    private static func warrantyIdentifier(for purchase: Purchase) -> String {
        warrantyIdentifierPrefix + purchase.stableReminderToken
    }

    /// The morning a purchase's warranty alert fires: 9:00 the same number of days before the cover runs
    /// out as the purchase's own return lead time. When that morning has gone, the next morning on or
    /// before the end is used, so a warranty entered late still gets an alert. Nil when nothing is left.
    static func warrantyFireDate(for purchase: Purchase, now: Date = Date()) -> Date? {
        guard needsWarrantyReminder(purchase), let warrantyEnd = purchase.warrantyEnd else { return nil }

        let calendar = Calendar.current
        let endDay = calendar.startOfDay(for: warrantyEnd)
        let lead = max(purchase.reminderDaysBefore, 0)
        guard var day = calendar.date(byAdding: .day, value: -lead, to: endDay) else { return nil }
        let earliest = now.addingTimeInterval(60)

        while day <= endDay {
            if let fire = calendar.date(bySettingHour: fireHour, minute: 0, second: 0, of: day), fire > earliest {
                return fire
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
            day = next
        }
        return nil
    }

    /// How many warranty alerts are still coming.
    static func pendingWarrantyReminderCount(for purchases: [Purchase], now: Date = Date()) -> Int {
        purchases.reduce(0) { count, purchase in
            warrantyFireDate(for: purchase, now: now) == nil ? count : count + 1
        }
    }

    /// Cancels any warranty alert already scheduled for the purchase and schedules a fresh one from its date.
    /// - Returns: true when a warranty alert is now scheduled.
    @discardableResult
    static func scheduleWarrantyReminder(for purchase: Purchase, now: Date = Date()) -> Bool {
        cancelWarrantyReminder(for: purchase)
        guard let fireDate = warrantyFireDate(for: purchase, now: now) else { return false }

        let content = UNMutableNotificationContent()
        content.userInfo = [purchaseTokenKey: purchase.stableReminderToken]
        content.sound = .default
        content.title = "Warranty ending"
        content.body = warrantyBody(for: purchase, fireDate: fireDate)

        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: warrantyIdentifier(for: purchase), content: content, trigger: trigger)
        center.add(request)
        return true
    }

    /// The alert text: the item, the store it came from and how much cover is left.
    private static func warrantyBody(for purchase: Purchase, fireDate: Date) -> String {
        guard let warrantyEnd = purchase.warrantyEnd else {
            return "The warranty on \(purchase.name) from \(purchase.store) is coming to an end."
        }

        let calendar = Calendar.current
        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: fireDate),
            to: calendar.startOfDay(for: warrantyEnd)
        ).day ?? 0

        switch days {
        case ...0:
            return "The warranty on \(purchase.name) from \(purchase.store) ends today."
        case 1:
            return "The warranty on \(purchase.name) from \(purchase.store) ends tomorrow."
        default:
            return "The warranty on \(purchase.name) from \(purchase.store) ends in \(days) days."
        }
    }

    /// Keeps a purchase's warranty alert in step with the date, the lead time or the status just changed.
    static func syncWarrantyReminder(for purchase: Purchase) {
        if needsWarrantyReminder(purchase) {
            scheduleWarrantyReminder(for: purchase)
        } else {
            cancelWarrantyReminder(for: purchase)
        }
    }

    static func cancelWarrantyReminder(for purchase: Purchase) {
        let ids = [warrantyIdentifier(for: purchase)]
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    // MARK: - Weekly digest

    /// How many weeks of digests are scheduled ahead, so the digest keeps arriving without opening the app.
    private static let digestWeeksAhead = 8

    /// What one digest says: how many deadlines fall in its week and the nearest of them, if any.
    struct WeeklyDigestSummary {
        let deadlineCount: Int
        let nearest: Purchase?
    }

    /// The morning the next digest goes out: 9:00 on the chosen weekday, at least a minute from now.
    static func nextDigestFireDate(weekday: Int = WeeklyDigestSetting.weekday, now: Date = Date()) -> Date? {
        let calendar = Calendar.current
        let wanted = min(max(weekday, 1), 7)
        let today = calendar.startOfDay(for: now)
        let earliest = now.addingTimeInterval(60)

        for offset in 0...7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  calendar.component(.weekday, from: day) == wanted,
                  let fire = calendar.date(bySettingHour: WeeklyDigestSetting.hour, minute: 0, second: 0, of: day),
                  fire > earliest else { continue }
            return fire
        }
        return nil
    }

    /// The deadlines a digest announces: purchases still waiting on a decision whose deadline falls in the seven
    /// days that start with the digest morning.
    static func digestSummary(for purchases: [Purchase], weekStarting fireDate: Date) -> WeeklyDigestSummary {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: fireDate)
        let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start

        let due = purchases
            .filter { purchase in
                guard !purchase.isArchived, needsReminder(purchase) else { return false }
                let deadlineDay = calendar.startOfDay(for: purchase.deadline)
                return deadlineDay >= start && deadlineDay < end
            }
            .sorted { $0.deadline < $1.deadline }

        return WeeklyDigestSummary(deadlineCount: due.count, nearest: due.first)
    }

    /// The alert text: how many deadlines fall in the week, then the nearest item and the store it came from.
    private static func digestContent(for summary: WeeklyDigestSummary) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.sound = .default

        guard let nearest = summary.nearest else {
            content.title = "A quiet week ahead"
            content.body = "No return deadlines in the next seven days. Nothing to send back this week."
            return content
        }

        let count = summary.deadlineCount
        content.title = count == 1 ? "1 deadline this week" : "\(count) deadlines this week"

        let day = nearest.deadline.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
        if count == 1 {
            content.body = "\(nearest.name) from \(nearest.store) is due \(day)."
        } else {
            content.body = "Nearest: \(nearest.name) from \(nearest.store), due \(day)."
        }
        return content
    }

    /// Schedules the coming weeks of the weekly digest from the purchases as they are now, or clears it when
    /// the user turned the digest off.
    /// - Returns: how many digests are now scheduled.
    @discardableResult
    static func scheduleWeeklyDigest(for purchases: [Purchase], now: Date = Date()) async -> Int {
        await cancelWeeklyDigest()
        guard WeeklyDigestSetting.isEnabled else { return 0 }
        guard var fireDate = nextDigestFireDate(weekday: WeeklyDigestSetting.weekday, now: now) else { return 0 }

        let calendar = Calendar.current
        var scheduled = 0

        for _ in 0..<digestWeeksAhead {
            let summary = digestSummary(for: purchases, weekStarting: fireDate)
            let content = digestContent(for: summary)
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let request = UNNotificationRequest(
                identifier: digestIdentifierPrefix + digestDayKey(for: fireDate),
                content: content,
                trigger: trigger
            )
            try? await center.add(request)
            scheduled += 1

            guard let next = calendar.date(byAdding: .day, value: 7, to: fireDate) else { break }
            fireDate = next
        }
        return scheduled
    }

    /// Clears every digest still waiting to go out. A digest the user was already shown is left in the tray.
    static func cancelWeeklyDigest() async {
        let requests = await center.pendingNotificationRequests()
        let ids = requests.map(\.identifier).filter { $0.hasPrefix(digestIdentifierPrefix) }
        if !ids.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: ids)
        }
    }

    private static let digestDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    /// The digest morning as a stable key, so a rescheduled digest replaces the one it takes over from.
    private static func digestDayKey(for date: Date) -> String {
        digestDayFormatter.string(from: date)
    }

    /// Clears every alert this app has scheduled — return reminders and refund chases — and schedules them all again.
    /// - Returns: how many alerts are pending afterwards.
    @MainActor
    @discardableResult
    static func rebuildReminders(for purchases: [Purchase]) async -> Int {
        let scheduled = await pendingReminders()
        let ids = scheduled.map(\.identifier)
        if !ids.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: ids)
        }

        var count = 0
        for purchase in purchases {
            if scheduleReminder(for: purchase) {
                count += 1
            }
            // A return still waiting on money gets its refund chase back alongside its deadline reminder.
            if scheduleRefundChase(for: purchase) {
                count += 1
            }
            // A warranty running out has its own morning alert, counted with the rest.
            if scheduleWarrantyReminder(for: purchase) {
                count += 1
            }
        }

        // The weekly digest comes back with them, counted from the purchases as they are now.
        await scheduleWeeklyDigest(for: purchases)
        return count
    }

    private static func pendingReminders() async -> [UNNotificationRequest] {
        let requests = await center.pendingNotificationRequests()
        return requests.filter {
            $0.identifier.hasPrefix(identifierPrefix)
                || $0.identifier.hasPrefix(refundIdentifierPrefix)
                || $0.identifier.hasPrefix(warrantyIdentifierPrefix)
                || $0.identifier.hasPrefix(digestIdentifierPrefix)
        }
    }

    // MARK: - Acting on a reminder

    /// Applies a lock screen action to the purchase the answered reminder belongs to.
    /// - Returns: true when the purchase was found and updated.
    @MainActor
    @discardableResult
    static func apply(_ action: ReminderAction, to request: UNNotificationRequest) -> Bool {
        guard let purchase = purchase(for: request) else { return false }

        switch action {
        case .markKept:
            purchase.status = .keep
            cancelReminder(for: purchase)
            purchase.snoozedUntil = nil
            // A purchase that is being kept no longer needs its warranty alert.
            cancelWarrantyReminder(for: purchase)
        case .markReturned:
            purchase.status = .returning
            cancelReminder(for: purchase)
            purchase.snoozedUntil = nil
        case .snoozeOneDay:
            if !snoozeReminder(for: purchase) {
                cancelReminder(for: purchase)
                purchase.snoozedUntil = nil
            }
        }

        try? purchase.modelContext?.save()
        ReturnClockWidget.reload()
        return true
    }

    /// Applies one of the two refund chase buttons to the purchase the answered alert belongs to.
    /// - Returns: true when the purchase was found and updated.
    @MainActor
    @discardableResult
    static func apply(_ action: RefundChaseAction, to request: UNNotificationRequest) -> Bool {
        guard let purchase = purchase(for: request) else { return false }

        switch action {
        case .refundReceived:
            purchase.refundedAt = Date()
            cancelRefundChase(for: purchase)
            purchase.refundChaseUntil = nil
        case .snoozeOneWeek:
            if !snoozeRefundChase(for: purchase) {
                cancelRefundChase(for: purchase)
                purchase.refundChaseUntil = nil
            }
        }

        try? purchase.modelContext?.save()
        ReturnClockWidget.reload()
        return true
    }

    /// The purchase an answered alert was scheduled for, found by the token it carries.
    @MainActor
    private static func purchase(for request: UNNotificationRequest) -> Purchase? {
        guard let token = purchaseToken(in: request) else { return nil }
        let context = PurchaseStore.shared.mainContext
        let purchases = (try? context.fetch(FetchDescriptor<Purchase>())) ?? []
        return purchases.first(where: { $0.reminderToken == token })
    }

    /// The purchase token a reminder was scheduled with, or nil when the request is not one of ours.
    static func purchaseToken(in request: UNNotificationRequest) -> String? {
        if let token = request.content.userInfo[purchaseTokenKey] as? String, !token.isEmpty {
            return token
        }
        for prefix in [identifierPrefix, refundIdentifierPrefix, warrantyIdentifierPrefix] where request.identifier.hasPrefix(prefix) {
            let token = String(request.identifier.dropFirst(prefix.count))
            if !token.isEmpty { return token }
        }
        return nil
    }

    // MARK: - Notification content

    /// The content shared by every reminder: the lock screen actions, the purchase it is about and a sound.
    private static func baseContent(for purchase: Purchase) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.categoryIdentifier = categoryIdentifier
        content.userInfo = [purchaseTokenKey: purchase.stableReminderToken]
        content.sound = .default
        return content
    }
}
