//
//  Purchase.swift
//  ReturnClock
//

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
    }
}

// MARK: - Countdown helpers

struct Countdown {
    let days: Int
    let isOverdue: Bool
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
}
