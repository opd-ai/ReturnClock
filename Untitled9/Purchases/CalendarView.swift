//
//  CalendarView.swift
//  ReturnClock
//

import SwiftUI
import SwiftData

struct CalendarView: View {
    @Query(sort: \Purchase.deadline, order: .forward) private var purchases: [Purchase]

    @State private var visibleMonth: Date
    @State private var selectedDay: Date?
    @State private var selectedPurchase: Purchase?

    private let accent = Color(red: 0.88, green: 0.32, blue: 0.25)
    private let calm = Color(red: 0.25, green: 0.6, blue: 0.35)
    private let calendar = Calendar.current

    init() {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: today)) ?? today
        _visibleMonth = State(initialValue: monthStart)
        _selectedDay = State(initialValue: today)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                monthCard
                daySection
            }
            .padding(.horizontal)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Calendar")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    goToToday()
                } label: {
                    Text("Today")
                        .font(.subheadline.weight(.semibold))
                }
                .tint(accent)
                .accessibilityLabel("Go to today")
            }
        }
        .navigationDestination(item: $selectedPurchase) { purchase in
            PurchaseDetailView(purchase: purchase)
        }
    }

    // MARK: Month card

    private var monthCard: some View {
        VStack(spacing: 12) {
            monthHeader
            weekdayHeader
            grid
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.05), radius: 8, y: 4)
    }

    private var monthHeader: some View {
        HStack(spacing: 8) {
            monthButton(systemName: "chevron.left", label: "Previous month") {
                shiftMonth(by: -1)
            }
            Spacer(minLength: 8)
            Text(monthTitle)
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            monthButton(systemName: "chevron.right", label: "Next month") {
                shiftMonth(by: 1)
            }
        }
    }

    private func monthButton(systemName: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.footnote.weight(.bold))
                .foregroundStyle(accent)
                .frame(width: 32, height: 32)
                .background(accent.opacity(0.12), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var weekdayHeader: some View {
        HStack(spacing: 0) {
            ForEach(weekdaySymbols.indices, id: \.self) { index in
                Text(weekdaySymbols[index])
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var grid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 2) {
            ForEach(days.indices, id: \.self) { index in
                dayCell(for: days[index])
            }
        }
    }

    @ViewBuilder
    private func dayCell(for day: Date?) -> some View {
        if let day {
            let dayItems = items(on: day)
            let isSelected = selectedDay.map { calendar.isDate($0, inSameDayAs: day) } ?? false
            let isToday = calendar.isDate(day, inSameDayAs: today)

            Button {
                withAnimation(.snappy(duration: 0.2)) {
                    selectedDay = day
                }
            } label: {
                VStack(spacing: 4) {
                    Text("\(calendar.component(.day, from: day))")
                        .font(.subheadline.weight(isSelected || isToday ? .bold : .medium))
                        .monospacedDigit()
                        .foregroundStyle(dayTint(isSelected: isSelected, isToday: isToday))
                        .frame(width: 32, height: 32)
                        .background {
                            if isSelected {
                                Circle()
                                    .fill(accent)
                            } else if isToday {
                                Circle()
                                    .strokeBorder(accent.opacity(0.55), lineWidth: 1.5)
                            }
                        }

                    HStack(spacing: 3) {
                        ForEach(statuses(on: day)) { status in
                            Circle()
                                .fill(status.color)
                                .frame(width: 5, height: 5)
                        }
                    }
                    .frame(height: 5)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(accessibilityLabel(for: day, items: dayItems))
            .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        } else {
            Color.clear
                .frame(height: 49)
        }
    }

    private func dayTint(isSelected: Bool, isToday: Bool) -> Color {
        if isSelected { return .white }
        if isToday { return accent }
        return .primary
    }

    // MARK: Selected day

    @ViewBuilder
    private var daySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            daySectionHeader

            if let selectedDay {
                let dayItems = items(on: selectedDay)
                if dayItems.isEmpty {
                    emptyDayCard
                } else {
                    ForEach(dayItems) { purchase in
                        PurchaseCardView(purchase: purchase)
                            .contentShape(Rectangle())
                            .onTapGesture { selectedPurchase = purchase }
                    }
                }
            } else {
                dayPromptCard
            }
        }
    }

    private var daySectionHeader: some View {
        HStack(spacing: 8) {
            Text(dayTitle)
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            if let count = selectedDayCount, count > 0 {
                Text(count == 1 ? "1 deadline" : "\(count) deadlines")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(accent)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(accent.opacity(0.12), in: Capsule())
            }
        }
    }

    private var emptyDayCard: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle()
                    .fill(calm.opacity(0.12))
                    .frame(width: 38, height: 38)
                Image(systemName: purchases.isEmpty ? "calendar.badge.plus" : "checkmark.seal.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(calm)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(purchases.isEmpty ? "No deadlines to show yet" : "Nothing due back on this day")
                    .font(.subheadline.weight(.semibold))
                Text(purchases.isEmpty
                     ? "Add a purchase and its return deadline shows up on this calendar."
                     : "No return windows end here. Enjoy the breathing room.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var dayPromptCard: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color(uiColor: .tertiarySystemFill))
                    .frame(width: 38, height: 38)
                Image(systemName: "hand.tap")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("Pick a day")
                    .font(.subheadline.weight(.semibold))
                Text("Tap any day in the month to see which purchases come due.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    // MARK: Dates and data

    private var today: Date {
        calendar.startOfDay(for: .now)
    }

    private var monthTitle: String {
        visibleMonth.formatted(.dateTime.month(.wide).year())
    }

    private var weekdaySymbols: [String] {
        let symbols = calendar.veryShortWeekdaySymbols
        let start = calendar.firstWeekday - 1
        return (0..<7).map { symbols[(start + $0) % 7] }
    }

    private var days: [Date?] {
        guard let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: visibleMonth)),
              let range = calendar.range(of: .day, in: .month, for: monthStart) else {
            return []
        }

        let leading = (calendar.component(.weekday, from: monthStart) - calendar.firstWeekday + 7) % 7
        var cells: [Date?] = Array(repeating: nil, count: leading)
        for day in range {
            cells.append(calendar.date(byAdding: .day, value: day - 1, to: monthStart))
        }
        while cells.count % 7 != 0 {
            cells.append(nil)
        }
        return cells
    }

    private var groupedByDay: [Date: [Purchase]] {
        Dictionary(grouping: purchases) { calendar.startOfDay(for: $0.deadline) }
    }

    private func items(on day: Date) -> [Purchase] {
        let matches = groupedByDay[calendar.startOfDay(for: day)] ?? []
        return matches.sorted { lhs, rhs in
            if lhs.deadline == rhs.deadline {
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
            return lhs.deadline < rhs.deadline
        }
    }

    private func statuses(on day: Date) -> [PurchaseStatus] {
        let present = Set(items(on: day).map(\.status))
        return PurchaseStatus.allCases.filter { present.contains($0) }
    }

    private var dayTitle: String {
        guard let selectedDay else { return "No day selected" }
        return selectedDay.formatted(.dateTime.weekday(.wide).month(.wide).day())
    }

    private var selectedDayCount: Int? {
        selectedDay.map { items(on: $0).count }
    }

    private func accessibilityLabel(for day: Date, items: [Purchase]) -> String {
        let dateText = day.formatted(.dateTime.weekday(.wide).month(.wide).day())
        if items.isEmpty { return dateText }
        return items.count == 1 ? "\(dateText), 1 deadline" : "\(dateText), \(items.count) deadlines"
    }

    // MARK: Actions

    private func shiftMonth(by value: Int) {
        guard let newMonth = calendar.date(byAdding: .month, value: value, to: visibleMonth) else { return }
        withAnimation(.snappy(duration: 0.25)) {
            visibleMonth = newMonth
            if let day = selectedDay, !calendar.isDate(day, equalTo: newMonth, toGranularity: .month) {
                selectedDay = nil
            }
        }
    }

    private func goToToday() {
        let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: today)) ?? today
        withAnimation(.snappy(duration: 0.25)) {
            visibleMonth = monthStart
            selectedDay = today
        }
    }
}

#Preview {
    NavigationStack {
        CalendarView()
    }
    .modelContainer(for: Purchase.self, inMemory: true)
}
