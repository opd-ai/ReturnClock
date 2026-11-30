//
//  Untitled9App.swift
//  Untitled9
//
//  Created by Neel Makhecha on 9/5/25.
//

import SwiftUI
import SwiftData

/// Sets up notifications as early as iOS allows, so an action answered from the lock screen is
/// handled even when answering it is what launched the app.
final class ReturnClockAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        ReminderNotificationHandler.shared.activate()
        return true
    }
}

@main
struct Untitled9App: App {
    @UIApplicationDelegateAdaptor(ReturnClockAppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(PurchaseStore.shared)
    }
}
