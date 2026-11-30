//
//  ReminderNotificationHandler.swift
//  ReturnClock
//

import Foundation
import UserNotifications

/// Receives the actions attached to a return reminder, including while the app is not running,
/// and the tap on the notification body that opens the app.
final class ReminderNotificationHandler: NSObject, UNUserNotificationCenterDelegate {

    static let shared = ReminderNotificationHandler()

    private override init() {
        super.init()
    }

    /// Registers the reminder's actions and takes over as the notification delegate.
    /// Called once when the app starts, before any alert can be answered.
    func activate() {
        NotificationManager.registerCategory()
        UNUserNotificationCenter.current().delegate = self
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let request = response.notification.request

        if let action = ReminderAction(rawValue: response.actionIdentifier) {
            Task { @MainActor in
                NotificationManager.apply(action, to: request)
                completionHandler()
            }
            return
        }

        if let action = RefundChaseAction(rawValue: response.actionIdentifier) {
            Task { @MainActor in
                NotificationManager.apply(action, to: request)
                completionHandler()
            }
            return
        }

        // A tap on the notification itself, which opens the app as before.
        completionHandler()
    }
}
