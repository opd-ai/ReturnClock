//
//  ReturnWindow.swift
//  ReturnClock
//

import Foundation
import SwiftData

/// How many days one store gives the user to return something.
@Model
final class ReturnWindow {
    var store: String
    var days: Int
    var addedAt: Date

    init(store: String, days: Int, addedAt: Date = Date()) {
        self.store = store
        self.days = days
        self.addedAt = addedAt
    }
}

// MARK: - Store matching and dates

extension ReturnWindow {
    /// Store names are compared without case or surrounding spaces, so "target " and "Target" are one store.
    static func normalize(_ store: String) -> String {
        store.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    var normalizedName: String { Self.normalize(store) }

    /// "30 days", or "1 day".
    var daysText: String { days == 1 ? "1 day" : "\(days) days" }

    /// The deadline a purchase at this store defaults to.
    static func deadline(from purchaseDate: Date, days: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: days, to: purchaseDate) ?? purchaseDate
    }

    /// The window saved for this store, if there is one.
    static func matching(store: String, in windows: [ReturnWindow]) -> ReturnWindow? {
        let key = normalize(store)
        guard !key.isEmpty else { return nil }
        return windows.first { $0.normalizedName == key }
    }
}
