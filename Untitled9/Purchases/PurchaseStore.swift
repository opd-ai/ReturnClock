//
//  PurchaseStore.swift
//  ReturnClock
//

import Foundation
import SwiftData

/// The app's one SwiftData store, shared by the views, by the code that handles reminder actions and
/// by the Home Screen widget, so an action taken from the lock screen writes to the same purchases —
/// and the same widget — the app is showing.
enum PurchaseStore {
    static let shared: ModelContainer = {
        SharedContainer.prepare()

        let schema = Schema([Purchase.self, ReturnWindow.self])
        let configuration = ModelConfiguration(schema: schema, url: SharedContainer.storeURL)

        if let container = try? ModelContainer(for: schema, configurations: [configuration]) {
            return container
        }

        // The shared store could not be opened, so keep working rather than starting empty.
        do {
            return try ModelContainer(for: Purchase.self, ReturnWindow.self)
        } catch {
            fatalError("ReturnClock could not open its purchase store: \(error)")
        }
    }()
}
