//
//  Purchase.swift
//  ReturnClock
//

import Foundation
import SwiftUI
import SwiftData

enum PurchaseStatus: String, Codable, CaseIterable, Identifiable {
    case decide
    case keep
    case returning
    case warranty

    var id: String { rawValue }

    var label: String {
        switch self {
        case .decide: return "Decide"
        case .keep: return "Keep"
        case .returning: return "Return"
        case .warranty: return "Warranty"
        }
    }

    var icon: String {
        switch self {
        case .decide: return "questionmark.circle"
        case .keep: return "heart"
        case .returning: return "arrow.uturn.left"
        case .warranty: return "shield"
        }
    }

    var color: Color {
        switch self {
        case .decide: return Color(red: 0.85, green: 0.55, blue: 0.15)
        case .keep: return Color(red: 0.25, green: 0.6, blue: 0.35)
        case .returning: return Color(red: 0.88, green: 0.32, blue: 0.25)
        case .warranty: return Color(red: 0.3, green: 0.45, blue: 0.75)
        }
    }
}

@Model
final class Purchase {
    var name: String
    var store: String
    var price: Double
    var purchaseDate: Date
    var deadline: Date
    var statusRawValue: String = PurchaseStatus.decide.rawValue
    var note: String = ""
    var reminderDaysBefore: Int = 3
    var receiptFileName: String?
    /// Key that stays with this purchase for good, so its scheduled notification can be found again after a relaunch.
    var reminderToken: String?
    /// The next morning a snoozed reminder is due, so the app knows one is still coming.
    var snoozedUntil: Date?
    /// The day the item was handed back to the store, stamped from the Return progress control.
    var returnedAt: Date?
    /// The day the store's money arrived, which settles the return.
    var refundedAt: Date?
    /// The carrier and tracking number of a sent-back return, e.g. "UPS 1Z999AA10123456784".
    var trackingNumber: String = ""
    /// How many days after the item went back its refund chase fires, taken from the setting as it was stamped.
    var refundChaseDays: Int = 14
    /// The morning a snoozed refund chase was moved to, so a week-on alert survives a rebuild.
    var refundChaseUntil: Date?
    /// The day the user put this record away in the Archive, which takes it off Home without deleting it.
    var archivedAt: Date?
    /// The day the manufacturer's or store's warranty runs out, kept beside the return deadline.
    var warrantyEnd: Date?

    var status: PurchaseStatus {
        get { PurchaseStatus(rawValue: statusRawValue) ?? .decide }
        set { statusRawValue = newValue.rawValue }
    }

    init(name: String, store: String, price: Double, purchaseDate: Date, deadline: Date, status: PurchaseStatus = .decide, note: String = "", reminderDaysBefore: Int = 3) {
        self.name = name
        self.store = store
        self.price = price
        self.purchaseDate = purchaseDate
        self.deadline = deadline
        self.statusRawValue = status.rawValue
        self.note = note
        self.reminderDaysBefore = reminderDaysBefore
        self.reminderToken = UUID().uuidString
    }
}

// MARK: - Countdown helpers

struct Countdown {
    let days: Int
    let isOverdue: Bool
    let text: String
    let color: Color
}

/// How much cover a purchase's warranty has left, and the colour that follows how close its end is.
struct WarrantyCountdown {
    let days: Int
    let isExpired: Bool
    let text: String
    let color: Color
}

extension Purchase {
    var countdown: Countdown {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let target = calendar.startOfDay(for: deadline)
        let days = calendar.dateComponents([.day], from: today, to: target).day ?? 0

        func make(_ text: String, _ color: Color, overdue: Bool = false) -> Countdown {
            Countdown(days: days, isOverdue: overdue, text: text, color: color)
        }

        if days < 0 {
            let overdue = abs(days)
            return make(overdue == 1 ? "1 day past" : "\(overdue) days past", Color(red: 0.82, green: 0.25, blue: 0.2), overdue: true)
        } else if days == 0 {
            return make("Last day", Color(red: 0.82, green: 0.25, blue: 0.2))
        } else if days == 1 {
            return make("1 day left", Color(red: 0.85, green: 0.45, blue: 0.15))
        } else if days <= 7 {
            return make("\(days) days left", Color(red: 0.85, green: 0.45, blue: 0.15))
        } else {
            return make("\(days) days left", Color(red: 0.25, green: 0.6, blue: 0.35))
        }
    }

    var formattedPrice: String {
        price.formatted(.currency(code: "USD"))
    }

    /// The warranty as the detail card reads it: the whole days of cover left, and the colour that runs
    /// from amber while the end is far off to red as the cover runs out.
    var warrantyCountdown: WarrantyCountdown? {
        guard let warrantyEnd else { return nil }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let end = calendar.startOfDay(for: warrantyEnd)
        let days = calendar.dateComponents([.day], from: today, to: end).day ?? 0
        let color = Self.warrantyColor(daysLeft: days)

        if days < 0 {
            let past = abs(days)
            return WarrantyCountdown(
                days: days,
                isExpired: true,
                text: past == 1 ? "1 day past" : "\(past) days past",
                color: color
            )
        }
        if days == 0 {
            return WarrantyCountdown(days: 0, isExpired: false, text: "Last day", color: color)
        }
        return WarrantyCountdown(
            days: days,
            isExpired: false,
            text: days == 1 ? "1 day left" : "\(days) days left",
            color: color
        )
    }

    /// Amber while the cover still has a season left, shading to red as the warranty end draws in.
    static func warrantyColor(daysLeft: Int) -> Color {
        let amber = (red: 0.85, green: 0.55, blue: 0.15)
        let red = (red: 0.82, green: 0.25, blue: 0.20)
        let closeness = min(max(1 - Double(daysLeft) / 90, 0), 1)
        return Color(
            red: amber.red + (red.red - amber.red) * closeness,
            green: amber.green + (red.green - amber.green) * closeness,
            blue: amber.blue + (red.blue - amber.blue) * closeness
        )
    }

    /// A return still waiting on the store's money: its status is Return and no refund has arrived.
    var isAwaitingRefund: Bool {
        status == .returning && refundedAt == nil
    }

    /// A return whose refund has landed, so nothing is left to chase.
    var isRefundSettled: Bool {
        status == .returning && refundedAt != nil
    }

    /// The carrier and tracking number the user saved, trimmed, or nil when they saved none yet.
    var trackingLabel: String? {
        let trimmed = trackingNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// The whole days the money has been out, counted from the day the item went back.
    /// Nil while the item has not been handed back yet, so there is no wait to speak of.
    var refundWaitDays: Int? {
        guard let returnedAt else { return nil }
        let calendar = Calendar.current
        let from = calendar.startOfDay(for: returnedAt)
        let today = calendar.startOfDay(for: Date())
        let days = calendar.dateComponents([.day], from: from, to: today).day ?? 0
        return max(0, days)
    }

    /// A record that is done with: kept for good, or a return whose money has already come back.
    var isSettledForArchive: Bool {
        status == .keep || isRefundSettled
    }

    /// A record the user put away, so it no longer appears on Home.
    var isArchived: Bool {
        archivedAt != nil
    }

    /// Whether the Archive can take this record: it is settled and still on Home.
    var canArchive: Bool {
        !isArchived && isSettledForArchive
    }

    /// How the settlement reads in the Archive: "Kept", or "Refunded 12 Apr".
    var settlementTitle: String {
        guard status == .returning, let refundedAt else { return "Kept" }
        return "Refunded \(ArchiveDate.short(refundedAt))"
    }

    /// The same settlement in a quiet lowercase, for the line under an archived item's name.
    var settlementDetail: String {
        guard status == .returning, let refundedAt else { return "kept" }
        return "refunded \(ArchiveDate.short(refundedAt))"
    }

    /// The day the record was put away, e.g. "12 Apr", or nil while it is still on Home.
    var archivedDayText: String? {
        archivedAt.map(ArchiveDate.short)
    }

    /// The notification identifier key for this purchase, created on first use for records stored before tokens existed.
    var stableReminderToken: String {
        if let token = reminderToken, !token.isEmpty { return token }
        let token = UUID().uuidString
        reminderToken = token
        try? modelContext?.save()
        return token
    }
}

// MARK: - Archive days

/// The day as the Archive spells it, e.g. "12 Apr".
enum ArchiveDate {
    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "d MMM"
        return formatter
    }()

    static func short(_ date: Date) -> String {
        formatter.string(from: date)
    }
}
