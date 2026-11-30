//
//  AlertsScheduleView.swift
//  ReturnClock
//

import SwiftUI
import SwiftData

/// Every alert ReturnClock will deliver, what it is about and the morning it fires:
/// return reminders, refund chases and the weekly digest, gathered under Today, Tomorrow, This week and Later.
struct AlertsScheduleView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Purchase.deadline, order: .forward) private var purchases: [Purchase]

    @State private var selectedPurchase: Purchase?
    @State private var isRebuilding = false

    @State private var alertTitle = ""
    @State private var alertMessage = ""
    @State private var showingAlert = false

    private let accent = Color(red: 0.88, green: 0.32, blue: 0.25)
    private let quietAmber = Color(red: 0.78, green: 0.53, blue: 0.10)
    private let digestTint = Color(red: 0.2, green: 0.45, blue: 0.85)
    private let cardBackground = Color(uiColor: .secondarySystemGroupedBackground)

    /// Everything still on Home: a record put away in the Archive no longer gets alerts.
    private var livePurchases: [Purchase] { purchases.filter { !$0.isArchived } }

    var body: some View {
        let groups = alertGroups

        List {
            Text("Everything ReturnClock will remind you about.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 0, leading: 18, bottom: 6, trailing: 18))

            if groups.isEmpty {
                emptyState
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 20, trailing: 16))
            } else {
                ForEach(groups) { group in
                    Section {
                        ForEach(group.entries) { entry in
                            row(for: entry)
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                        }
                    } header: {
                        Text(group.title.uppercased())
                            .font(.caption.weight(.semibold))
                            .tracking(0.6)
                            .foregroundStyle(.secondary)
                    }
                }

                Text("A tap opens the purchase an alert is about.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 28, trailing: 16))
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Alerts")
        .navigationBarTitleDisplayMode(.large)
        .navigationDestination(item: $selectedPurchase) { purchase in
            PurchaseDetailView(purchase: purchase)
        }
        .alert(alertTitle, isPresented: $showingAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(alertMessage)
        }
    }

    // MARK: - The schedule

    /// Every alert still to come, the soonest morning first.
    private var entries: [ScheduleEntry] {
        let now = Date()
        var result: [ScheduleEntry] = []

        for purchase in livePurchases {
            if NotificationManager.needsReminder(purchase),
               let fire = reminderFireDate(for: purchase, now: now) {
                result.append(reminderEntry(for: purchase, fireDate: fire, now: now))
            }

            if let fire = NotificationManager.refundChaseFireDate(for: purchase, now: now) {
                result.append(chaseEntry(for: purchase, fireDate: fire))
            }
        }

        if let digest = digestEntry(now: now) {
            result.append(digest)
        }

        return result.sorted { $0.fireDate < $1.fireDate }
    }

    /// The alerts gathered under their heading, in the order Today, Tomorrow, This week, Later.
    private var alertGroups: [AlertGroup] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        var todayEntries: [ScheduleEntry] = []
        var tomorrowEntries: [ScheduleEntry] = []
        var weekEntries: [ScheduleEntry] = []
        var laterEntries: [ScheduleEntry] = []

        for entry in entries {
            let day = calendar.startOfDay(for: entry.fireDate)
            let days = calendar.dateComponents([.day], from: today, to: day).day ?? 0

            switch days {
            case ...0:
                todayEntries.append(entry)
            case 1:
                tomorrowEntries.append(entry)
            case 2...6:
                weekEntries.append(entry)
            default:
                laterEntries.append(entry)
            }
        }

        var groups: [AlertGroup] = []
        if !todayEntries.isEmpty {
            groups.append(AlertGroup(id: "today", title: title("Today", for: todayEntries, showsTime: true), entries: todayEntries))
        }
        if !tomorrowEntries.isEmpty {
            groups.append(AlertGroup(id: "tomorrow", title: title("Tomorrow", for: tomorrowEntries, showsTime: true), entries: tomorrowEntries))
        }
        if !weekEntries.isEmpty {
            groups.append(AlertGroup(id: "week", title: "This week", entries: weekEntries))
        }
        if !laterEntries.isEmpty {
            groups.append(AlertGroup(id: "later", title: "Later", entries: laterEntries))
        }
        return groups
    }

    /// A heading with the morning it fires on, e.g. "Today, 9:00 AM", when every alert in it shares that morning.
    private func title(_ name: String, for entries: [ScheduleEntry], showsTime: Bool) -> String {
        guard showsTime, let first = entries.first?.fireDate else { return name }
        let sameMorning = entries.allSatisfy { abs($0.fireDate.timeIntervalSince(first)) < 60 }
        guard sameMorning else { return name }
        return "\(name), \(first.formatted(date: .omitted, time: .shortened))"
    }

    // MARK: - Building one alert

    /// The morning a purchase's return reminder fires: the snoozed morning when it was moved on, else the usual one.
    private func reminderFireDate(for purchase: Purchase, now: Date) -> Date? {
        if let snoozed = purchase.snoozedUntil, snoozed > now {
            return snoozed
        }
        return NotificationManager.fireDate(for: purchase, now: now)
    }

    private func reminderEntry(for purchase: Purchase, fireDate: Date, now: Date) -> ScheduleEntry {
        let calendar = Calendar.current
        let isSnoozed = NotificationManager.isSnoozed(purchase, now: now)
        let deadlineDay = calendar.startOfDay(for: purchase.deadline)
        let fireDay = calendar.startOfDay(for: fireDate)
        let daysBefore = calendar.dateComponents([.day], from: fireDay, to: deadlineDay).day ?? purchase.reminderDaysBefore

        let detail: String
        if isSnoozed {
            detail = "snoozed reminder"
        } else {
            switch daysBefore {
            case ...0:
                detail = "the last day to return"
            case 1:
                detail = "1 day before the deadline"
            default:
                detail = "\(daysBefore) days before the deadline"
            }
        }

        let countdown = purchase.countdown
        return ScheduleEntry(
            id: "reminder-\(purchase.persistentModelID)",
            kind: .reminder,
            purchase: purchase,
            title: purchase.name,
            subtitle: subtitle(store: purchase.store, detail: detail),
            pillText: countdown.text,
            tint: countdown.color,
            icon: "bell.fill",
            fireDate: fireDate
        )
    }

    private func chaseEntry(for purchase: Purchase, fireDate: Date) -> ScheduleEntry {
        let days = purchase.refundWaitDays ?? 0
        let pill: String
        let tint: Color

        if days < 1 {
            pill = "out today"
            tint = Color.secondary
        } else if days < 14 {
            pill = days == 1 ? "1 day out" : "\(days) days out"
            tint = Color.secondary
        } else if days < 30 {
            pill = "Waiting \(days) days"
            tint = quietAmber
        } else {
            pill = "Waiting \(days) days"
            tint = accent
        }

        return ScheduleEntry(
            id: "chase-\(purchase.persistentModelID)",
            kind: .chase,
            purchase: purchase,
            title: purchase.name,
            subtitle: subtitle(store: purchase.store, detail: "refund still missing"),
            pillText: pill,
            tint: tint,
            icon: "bell.fill",
            fireDate: fireDate
        )
    }

    /// The one weekly digest row, shown while the digest is on. It opens Settings rather than a purchase.
    private func digestEntry(now: Date) -> ScheduleEntry? {
        guard WeeklyDigestSetting.isEnabled else { return nil }
        guard let fireDate = NotificationManager.nextDigestFireDate(weekday: WeeklyDigestSetting.weekday, now: now) else {
            return nil
        }

        let summary = NotificationManager.digestSummary(for: livePurchases, weekStarting: fireDate)
        let deadlines: String
        switch summary.deadlineCount {
        case 0:
            deadlines = "no deadlines in the coming week"
        case 1:
            deadlines = "1 deadline in the coming week"
        default:
            deadlines = "\(summary.deadlineCount) deadlines in the coming week"
        }

        let morning = WeeklyDigestSetting.label(for: WeeklyDigestSetting.weekday)
        return ScheduleEntry(
            id: "digest",
            kind: .digest,
            purchase: nil,
            title: "Weekly digest",
            subtitle: "\(morning) mornings · \(deadlines)",
            pillText: nil,
            tint: digestTint,
            icon: "envelope.fill",
            fireDate: fireDate
        )
    }

    /// The line under an item's name: the store it came from, then what the alert is about.
    private func subtitle(store: String, detail: String) -> String {
        let trimmed = store.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? detail : "\(trimmed) · \(detail)"
    }

    // MARK: - Rows

    private func row(for entry: ScheduleEntry) -> some View {
        Button {
            open(entry)
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(entry.tint.opacity(0.16))
                        .frame(width: 42, height: 42)
                    Image(systemName: entry.icon)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(entry.tint)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Text(entry.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }

                Spacer(minLength: 8)

                if let pill = entry.pillText {
                    Text(pill)
                        .font(.footnote.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(entry.tint)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(entry.tint.opacity(0.15), in: Capsule())
                } else {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .shadow(color: .black.opacity(0.04), radius: 6, y: 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.title), \(entry.subtitle), \(entry.pillText ?? "weekly digest")")
        .accessibilityHint(entry.kind == .digest ? "Opens Settings" : "Opens the purchase this alert is about")
        .accessibilityAddTraits(.isButton)
    }

    /// A reminder or a chase opens its purchase; the digest row opens the settings that schedule it.
    private func open(_ entry: ScheduleEntry) {
        switch entry.kind {
        case .reminder, .chase:
            if let purchase = entry.purchase {
                selectedPurchase = purchase
            }
        case .digest:
            dismiss()
            AppTab.select(.settings)
        }
    }

    // MARK: - Empty

    private var emptyState: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(digestTint.opacity(0.12))
                    .frame(width: 88, height: 88)
                Image(systemName: "bell.slash")
                    .font(.system(size: 36, weight: .medium))
                    .foregroundStyle(digestTint)
            }

            Text("Nothing scheduled yet")
                .font(.title3.weight(.semibold))

            Text("No return reminders, refund chases or digest are coming up. A purchase with a deadline gets its reminder here, and Rebuild Reminders brings back everything that is missing.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                rebuild()
            } label: {
                HStack(spacing: 8) {
                    if isRebuilding {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: "bell.badge")
                            .font(.footnote.weight(.semibold))
                    }
                    Text("Rebuild Reminders")
                        .font(.headline)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(accent)
                .foregroundStyle(.white)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(isRebuilding)
            .padding(.top, 4)

            Text("Everything stays on this iPhone. Alerts are local notifications iOS delivers for you.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.vertical, 28)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .shadow(color: .black.opacity(0.05), radius: 10, y: 4)
    }

    // MARK: - Actions

    /// Clears every alert this app scheduled and schedules them all again from the purchases as they are now.
    private func rebuild() {
        guard !isRebuilding else { return }
        isRebuilding = true
        let snapshot = livePurchases

        Task { @MainActor in
            defer { isRebuilding = false }

            await NotificationManager.requestPermissionIfNeeded()

            guard await NotificationManager.canDeliverNotifications() else {
                presentAlert(
                    "Notifications Are Off",
                    "ReturnClock can only remind you when notifications are allowed. Turn them on in Settings > Notifications > ReturnClock, then try again."
                )
                return
            }

            let scheduled = await NotificationManager.rebuildReminders(for: snapshot)
            try? modelContext.save()

            if scheduled == 0 {
                presentAlert(
                    "Reminders Rebuilt",
                    "There is nothing to schedule right now. Kept purchases and returns whose refund already arrived don't get reminders, and a deadline already inside its reminder window has no morning left to alert on."
                )
            } else {
                presentAlert(
                    "Reminders Rebuilt",
                    "\(scheduled) reminder\(scheduled == 1 ? "" : "s") scheduled, refund chases included."
                )
            }
        }
    }

    private func presentAlert(_ title: String, _ message: String) {
        alertTitle = title
        alertMessage = message
        showingAlert = true
    }
}

// MARK: - One alert

/// One alert on the schedule: a return reminder, a refund chase or the weekly digest.
private struct ScheduleEntry: Identifiable {
    enum Kind {
        case reminder
        case chase
        case digest
    }

    let id: String
    let kind: Kind
    let purchase: Purchase?
    let title: String
    let subtitle: String
    let pillText: String?
    let tint: Color
    let icon: String
    let fireDate: Date
}

/// The alerts gathered under one heading, e.g. "Tomorrow, 9:00 AM".
private struct AlertGroup: Identifiable {
    let id: String
    let title: String
    let entries: [ScheduleEntry]
}

#Preview {
    NavigationStack {
        AlertsScheduleView()
    }
    .modelContainer(for: [Purchase.self, ReturnWindow.self], inMemory: true)
}
