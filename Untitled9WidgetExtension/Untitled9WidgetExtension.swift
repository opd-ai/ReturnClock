//
//  Untitled9WidgetExtension.swift
//  Untitled9WidgetExtension
//
//  Keeps the next return deadlines on the Home Screen: the nearest one in the small size, the
//  next three in the medium size, read from the App Group store the app writes to.
//

import WidgetKit
import SwiftUI
import SwiftData

// MARK: - Shared store

/// The App Group the app and this extension both read from.
private enum SharedStore {
    static let appGroupIdentifier = "group.com.organizationName.ReturnClock.shared"
    static let fileName = "ReturnClock.store"

    static var url: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier)?
            .appending(path: fileName)
    }
}

/// A read-only mirror of the app's `Purchase` model, which lives in the app's own module.
/// The properties match the app's exactly, because both read the same SwiftData store.
enum PurchaseStatus: String {
    case decide
    case keep
    case returning
    case warranty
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
    var reminderToken: String?
    var snoozedUntil: Date?
    /// Mirrors the app's return progress: the day the item went back and the day the refund landed.
    var returnedAt: Date?
    var refundedAt: Date?
    /// Mirrors the app's refund chase: how many days after it went back it chases, and a snoozed morning.
    var refundChaseDays: Int = 14
    var refundChaseUntil: Date?
    /// Mirrors the app's archive: the day a settled record was put away, which leaves Home.
    var archivedAt: Date?
    /// Mirrors the app's warranty: the day the cover runs out, kept beside the return deadline.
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
    }
}

/// A read-only mirror of the app's `ReturnWindow` model, kept in the widget's schema so opening the
/// shared store here never drops the return windows the app saved for each store.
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

// MARK: - Timeline model

/// One open deadline the widget shows: the item, the store it came from, the day its window closes
/// and the morning its reminder fires.
struct DeadlineSnapshot {
    let name: String
    let store: String
    let deadline: Date
    let reminderMorning: Date?

    /// Three sample deadlines, so the gallery preview fills the medium size the way real ones do.
    static let placeholders: [DeadlineSnapshot] = {
        let calendar = Calendar.current
        let morning = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: Date())

        func inDays(_ offset: Int) -> Date {
            calendar.date(byAdding: .day, value: offset, to: Date()) ?? Date()
        }

        return [
            DeadlineSnapshot(name: "Noise-cancelling headphones", store: "Best Buy", deadline: inDays(2), reminderMorning: morning),
            DeadlineSnapshot(name: "Running shoes", store: "Target", deadline: inDays(6), reminderMorning: morning),
            DeadlineSnapshot(name: "Stand mixer", store: "John Lewis", deadline: inDays(13), reminderMorning: morning)
        ]
    }()
}

struct DeadlineEntry: TimelineEntry {
    let date: Date
    /// Every open deadline, the one that closes first at the top. The small size shows the first,
    /// the medium size the first three.
    let deadlines: [DeadlineSnapshot]

    /// How many open deadlines the medium size leaves off the list.
    var hiddenCount: Int { max(deadlines.count - 3, 0) }
}

// MARK: - Provider

struct DeadlineProvider: TimelineProvider {
    func placeholder(in context: Context) -> DeadlineEntry {
        DeadlineEntry(date: Date(), deadlines: DeadlineSnapshot.placeholders)
    }

    func getSnapshot(in context: Context, completion: @escaping (DeadlineEntry) -> Void) {
        let now = Date()
        let deadlines = openDeadlines(now: now)
        completion(DeadlineEntry(date: now, deadlines: deadlines.isEmpty ? DeadlineSnapshot.placeholders : deadlines))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DeadlineEntry>) -> Void) {
        let now = Date()
        let midnight = Calendar.current.date(
            byAdding: .day,
            value: 1,
            to: Calendar.current.startOfDay(for: now)
        ) ?? now.addingTimeInterval(3600)

        var entries = [DeadlineEntry(date: now, deadlines: openDeadlines(now: now))]
        if midnight > now {
            entries.append(DeadlineEntry(date: midnight, deadlines: openDeadlines(now: midnight)))
        }

        completion(Timeline(entries: entries, policy: .after(midnight)))
    }

    /// Reads the purchases from the shared store and orders every open deadline: the ones still ahead
    /// first, earliest first; when they have all passed, the most recent past ones instead.
    /// Kept purchases are done with, and a record put away in the archive has left Home,
    /// so neither ever appears.
    private func openDeadlines(now: Date) -> [DeadlineSnapshot] {
        guard let url = SharedStore.url else { return [] }
        let schema = Schema([Purchase.self, ReturnWindow.self])
        let configuration = ModelConfiguration(schema: schema, url: url)
        guard let container = try? ModelContainer(for: schema, configurations: [configuration]) else {
            return []
        }

        let context = ModelContext(container)
        let purchases = (try? context.fetch(FetchDescriptor<Purchase>())) ?? []
        let open = purchases.filter { $0.status != .keep && $0.archivedAt == nil }
        guard !open.isEmpty else { return [] }

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let upcoming = open.filter { calendar.startOfDay(for: $0.deadline) >= today }

        let ordered: [Purchase]
        if upcoming.isEmpty {
            ordered = open.sorted { $0.deadline > $1.deadline }
        } else {
            ordered = upcoming.sorted { $0.deadline < $1.deadline }
        }

        return ordered.map { purchase in
            DeadlineSnapshot(
                name: purchase.name,
                store: purchase.store,
                deadline: purchase.deadline,
                reminderMorning: reminderMorning(for: purchase, now: now)
            )
        }
    }

    /// Mirrors the app's reminder timing: 9:00 on the morning `reminderDaysBefore` days before the
    /// deadline, or the morning a snoozed reminder was moved to.
    private func reminderMorning(for purchase: Purchase, now: Date) -> Date? {
        switch purchase.status {
        case .keep, .returning:
            return nil
        case .decide, .warranty:
            break
        }

        if let snoozed = purchase.snoozedUntil, snoozed > now {
            return snoozed
        }

        let calendar = Calendar.current
        let deadlineDay = calendar.startOfDay(for: purchase.deadline)
        let lead = max(purchase.reminderDaysBefore, 0)
        guard var day = calendar.date(byAdding: .day, value: -lead, to: deadlineDay) else { return nil }

        let earliest = now.addingTimeInterval(60)
        while day <= deadlineDay {
            if let fire = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day), fire > earliest {
                return fire
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
            day = next
        }
        return nil
    }
}

// MARK: - Colours and copy

private enum DeadlineStyle {
    static let urgent = Color(red: 0.82, green: 0.25, blue: 0.20)
    static let soon = Color(red: 0.85, green: 0.45, blue: 0.15)
    static let comfortable = Color(red: 0.25, green: 0.60, blue: 0.35)

    static func color(for days: Int) -> Color {
        if days <= 0 { return urgent }
        if days <= 7 { return soon }
        return comfortable
    }

    static func countdown(for days: Int) -> String {
        if days < 0 {
            let overdue = abs(days)
            return overdue == 1 ? "1 day past" : "\(overdue) days past"
        }
        if days == 0 { return "Last day" }
        if days == 1 { return "1 day left" }
        return "\(days) days left"
    }
}

private func daysLeft(deadline: Date, from date: Date) -> Int {
    let calendar = Calendar.current
    return calendar.dateComponents(
        [.day],
        from: calendar.startOfDay(for: date),
        to: calendar.startOfDay(for: deadline)
    ).day ?? 0
}

// MARK: - Pieces

private struct CountdownPill: View {
    let days: Int
    var prominent = false

    private var color: Color { DeadlineStyle.color(for: days) }

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "clock.badge.exclamationmark")
                .font(.system(size: prominent ? 11 : 9, weight: .bold))
            Text(DeadlineStyle.countdown(for: days))
                .font(prominent ? .subheadline.weight(.bold) : .caption.weight(.bold))
                .monospacedDigit()
        }
        .foregroundStyle(color)
        .padding(.horizontal, prominent ? 11 : 8)
        .padding(.vertical, prominent ? 6 : 4)
        .background(color.opacity(0.14), in: Capsule())
    }
}

private struct ReminderLine: View {
    let morning: Date?

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: morning == nil ? "bell.slash" : "bell")
                .font(.caption2.weight(.semibold))

            if let morning {
                Text(morning, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute())
                    .font(.caption2)
            } else {
                Text("No reminder set")
                    .font(.caption2)
            }
        }
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
}

// MARK: - Views

struct DeadlineWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DeadlineEntry

    var body: some View {
        if entry.deadlines.isEmpty {
            emptyState
        } else if family == .systemMedium {
            mediumContent
        } else {
            smallContent(entry.deadlines[0])
        }
    }

    private func eyebrow(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .tracking(0.7)
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }

    private func smallContent(_ deadline: DeadlineSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            eyebrow("NEXT DEADLINE")

            Text(deadline.name)
                .font(.headline)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .padding(.top, 5)

            HStack(spacing: 5) {
                Image(systemName: "bag")
                    .font(.caption2)
                Text(deadline.store)
                    .font(.caption)
                    .lineLimit(1)
            }
            .foregroundStyle(.secondary)
            .padding(.top, 2)

            Spacer(minLength: 6)

            CountdownPill(days: daysLeft(deadline: deadline.deadline, from: entry.date))

            ReminderLine(morning: deadline.reminderMorning)
                .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// The medium size lists the three deadlines that close first, then says how many it left out.
    private var mediumContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            eyebrow("NEXT DEADLINES")
                .padding(.bottom, 6)

            VStack(alignment: .leading, spacing: 7) {
                ForEach(Array(entry.deadlines.prefix(3).enumerated()), id: \.offset) { _, deadline in
                    deadlineRow(deadline)
                }
            }

            Spacer(minLength: 0)

            if entry.hiddenCount > 0 {
                Text("+\(entry.hiddenCount) more")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func deadlineRow(_ deadline: DeadlineSnapshot) -> some View {
        let days = daysLeft(deadline: deadline.deadline, from: entry.date)

        return HStack(spacing: 7) {
            Circle()
                .fill(DeadlineStyle.color(for: days))
                .frame(width: 6, height: 6)

            Text(deadline.name)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(deadline.store)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Spacer(minLength: 6)

            CountdownPill(days: days)
                .fixedSize()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "alarm")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.secondary)

            Text("All clear")
                .font(.headline)

            Text("No return deadlines to watch. Add a purchase in ReturnClock and its deadline lands here.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: - Widget

struct ReturnClockWidget: Widget {
    let kind: String = "com.organizationName.ReturnClock.untitled9widgetextension.widget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DeadlineProvider()) { entry in
            DeadlineWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    Color(uiColor: .secondarySystemGroupedBackground)
                }
                .widgetURL(URL(string: "returnclock://home"))
        }
        .configurationDisplayName("Next Deadlines")
        .description("The purchases whose return windows close next: the nearest one, or three at a glance with the days left for each.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct Untitled9WidgetExtensionBundle: WidgetBundle {
    var body: some Widget {
        ReturnClockWidget()
    }
}
