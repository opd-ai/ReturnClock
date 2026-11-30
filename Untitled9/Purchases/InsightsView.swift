//
//  InsightsView.swift
//  ReturnClock
//

import SwiftUI
import SwiftData

struct InsightsView: View {
    @Query(sort: \Purchase.deadline, order: .forward) private var purchases: [Purchase]

    @State private var showingHistory = false

    private let calendar = Calendar.current
    private let accent = Color(red: 0.88, green: 0.32, blue: 0.25)
    private let soonTint = Color(red: 0.85, green: 0.45, blue: 0.15)
    private let calmTint = Color(red: 0.25, green: 0.6, blue: 0.35)
    private let blueTint = Color(red: 0.3, green: 0.45, blue: 0.75)

    private let cardBackground = Color(uiColor: .secondarySystemGroupedBackground)

    /// How tall the tallest bar of the six-month chart gets.
    private let chartHeight: CGFloat = 84

    var body: some View {
        NavigationStack {
            Group {
                if purchases.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        VStack(spacing: 16) {
                            heroCard
                            statsRow
                            refundsCard
                            storeBreakdownCard
                            spendingCard
                            monthCard
                        }
                        .padding(.horizontal)
                        .padding(.top, 6)
                        .padding(.bottom, 28)
                    }
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Insights")
            .navigationDestination(isPresented: $showingHistory) {
                RefundHistoryView()
            }
        }
    }

    // MARK: - Hero

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.uturn.backward")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(accent)
                    .frame(width: 24, height: 24)
                    .background(accent.opacity(0.12), in: Circle())

                Text("Still returnable")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                Spacer(minLength: 8)

                Text(returnable.count == 1 ? "1 open" : "\(returnable.count) open")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(accent.opacity(0.12), in: Capsule())
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(currency(returnableTotal))
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .contentTransition(.numericText())

                Text(heroSubtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: .black.opacity(0.05), radius: 8, y: 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(currency(returnableTotal)) still returnable, \(returnable.count == 1 ? "1 open window" : "\(returnable.count) open windows")")
    }

    private var heroSubtitle: String {
        let count = returnable.count
        guard count > 0 else { return "No return windows left open right now." }
        let purchaseText = count == 1 ? "1 purchase" : "\(count) purchases"
        return "across \(purchaseText) with a deadline ahead"
    }

    // MARK: - Stats row

    private var statsRow: some View {
        HStack(spacing: 10) {
            metricCard(
                icon: "calendar.badge.clock",
                tint: dueSoonCount > 0 ? soonTint : calmTint,
                value: "\(dueSoonCount)",
                label: "Next 7 days"
            )
            metricCard(
                icon: "hourglass",
                tint: closestDays == nil ? Color.secondary : closestTint,
                value: closestText,
                label: "Closest deadline"
            )
            metricCard(
                icon: "tag",
                tint: blueTint,
                value: currency(averagePrice),
                label: "Avg purchase"
            )
        }
    }

    private func metricCard(icon: String, tint: Color, value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.caption.weight(.bold))
                .foregroundStyle(tint)
                .frame(width: 26, height: 26)
                .background(tint.opacity(0.12), in: Circle())

            Text(value)
                .font(.title3.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .contentTransition(.numericText())

            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 3)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(value)")
    }

    // MARK: - Refunds

    private var refundsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "shippingbox")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(accent)
                    .frame(width: 24, height: 24)
                    .background(accent.opacity(0.12), in: Circle())

                Text("Owed by stores")
                    .font(.headline)

                Spacer(minLength: 8)

                if !refundsAwaiting.isEmpty {
                    Text(refundsAwaiting.count == 1 ? "1 return" : "\(refundsAwaiting.count) returns")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(accent)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(accent.opacity(0.12), in: Capsule())
                        .lineLimit(1)
                }
            }

            refundsFigures
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(refundsAccessibilityLabel)

            Divider()

            historyButton
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.05), radius: 8, y: 4)
    }

    @ViewBuilder
    private var refundsFigures: some View {
        if refundsAwaiting.isEmpty {
            Text("No refunds outstanding")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text(currency(refundsOwed))
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .contentTransition(.numericText())

                Text(refundsCountLine)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(refundsWaitLine)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let longest = refundsLongest, let line = refundsLongestLine(longest) {
                    Text(line)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var historyButton: some View {
        Button {
            showingHistory = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.footnote.weight(.semibold))

                Text("History")
                    .font(.subheadline.weight(.semibold))

                Spacer(minLength: 8)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .foregroundStyle(accent)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Refund history")
        .accessibilityHint("Every refund the stores have paid back")
    }

    // MARK: - Store breakdown

    private var storeBreakdownCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Returnable by store")
                .font(.headline)

            if storeTotals.isEmpty {
                Text("Every return window has closed, so there are no dollars left to bring back.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: 14) {
                    ForEach(storeTotals) { entry in
                        storeRow(entry)
                    }
                }

                Text("Bar length follows the dollars still returnable; each colour is the status carrying most of that store's value.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.05), radius: 8, y: 4)
    }

    private func storeRow(_ entry: StoreTotal) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Circle()
                    .fill(entry.status.color)
                    .frame(width: 7, height: 7)

                Text(entry.store)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)

                Text(entry.count == 1 ? "1 item" : "\(entry.count) items")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer(minLength: 8)

                Text(currency(entry.total))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color(uiColor: .tertiarySystemFill))

                    Capsule()
                        .fill(entry.status.color)
                        .frame(width: max(8, proxy.size.width * fraction(of: entry.total)))
                }
            }
            .frame(height: 8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.store): \(currency(entry.total)) still returnable across \(entry.count == 1 ? "1 purchase" : "\(entry.count) purchases")")
    }

    private func fraction(of total: Double) -> Double {
        guard topStoreTotal > 0 else { return 0 }
        return min(max(total / topStoreTotal, 0), 1)
    }

    // MARK: - Spending by month

    private var spendingCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "chart.bar")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(accent)
                    .frame(width: 24, height: 24)
                    .background(accent.opacity(0.12), in: Circle())

                Text("Spending by month")
                    .font(.headline)

                Spacer(minLength: 8)
            }

            if hasPurchasesInWindow {
                VStack(alignment: .leading, spacing: 4) {
                    Text(currency(sixMonthTotal))
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                        .contentTransition(.numericText())

                    Text(spendingSummaryLine)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                spendingBars
            } else {
                Text("Nothing to chart yet — no purchase is dated in the last six months.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.05), radius: 8, y: 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spendingAccessibilityLabel)
    }

    private var spendingBars: some View {
        HStack(alignment: .bottom, spacing: 10) {
            ForEach(monthBuckets) { bucket in
                VStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(bucket.count > 0 ? accent : Color(uiColor: .tertiarySystemFill))
                        .frame(width: 16, height: barHeight(for: bucket))
                        .frame(height: chartHeight, alignment: .bottom)

                    Text(bucket.initial)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func barHeight(for bucket: MonthBucket) -> CGFloat {
        guard bucket.count > 0 else { return 3 }
        let top = monthBuckets.map(\.total).max() ?? 0
        guard top > 0 else { return 3 }
        let fraction = min(max(bucket.total / top, 0), 1)
        return max(8, chartHeight * fraction)
    }

    private var spendingSummaryLine: String {
        guard let biggest = biggestMonth else { return "No purchases in this window" }
        return "across 6 months · \(biggest.name) was the biggest"
    }

    private var spendingAccessibilityLabel: String {
        guard hasPurchasesInWindow else {
            return "Spending by month. Nothing to chart yet."
        }
        var label = "\(currency(sixMonthTotal)) spent across the last 6 months."
        if let biggest = biggestMonth {
            label += " \(biggest.name) was the biggest month."
        }
        return label
    }

    private var hasPurchasesInWindow: Bool {
        monthBuckets.contains { $0.count > 0 }
    }

    private var sixMonthTotal: Double {
        monthBuckets.reduce(0) { $0 + $1.total }
    }

    /// The month that cost the most, the more recent one when two months tie.
    private var biggestMonth: MonthBucket? {
        var best: MonthBucket?
        for bucket in monthBuckets where bucket.total > 0 {
            if let current = best {
                if bucket.total >= current.total { best = bucket }
            } else {
                best = bucket
            }
        }
        return best
    }

    // MARK: - This month

    private var monthCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "calendar.badge.plus")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(accent)
                    .frame(width: 24, height: 24)
                    .background(accent.opacity(0.12), in: Circle())

                Text("This month")
                    .font(.headline)

                Spacer(minLength: 8)

                Text(monthName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(accent.opacity(0.12), in: Capsule())
            }

            HStack(spacing: 0) {
                monthStat(
                    value: "\(thisMonth.count)",
                    label: thisMonth.count == 1 ? "purchase added" : "purchases added"
                )

                Divider()
                    .frame(height: 36)
                    .padding(.horizontal, 16)

                monthStat(
                    value: currency(thisMonthTotal),
                    label: "total spent"
                )
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.05), radius: 8, y: 4)
    }

    private func monthStat(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(.title3.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .contentTransition(.numericText())

            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Empty state

    private var emptyState: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(accent.opacity(0.1))
                    .frame(width: 96, height: 96)
                Image(systemName: "chart.pie")
                    .font(.system(size: 38, weight: .medium))
                    .foregroundStyle(accent)
            }

            Text("Nothing to measure yet")
                .font(.title3.weight(.semibold))

            Text("Add a purchase and this tab shows what your return windows are worth.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Figures

    /// Purchases whose return window is still open: the deadline is today or later.
    private var returnable: [Purchase] {
        purchases.filter { daysLeft(for: $0) >= 0 }
    }

    private var returnableTotal: Double {
        returnable.reduce(0) { $0 + $1.price }
    }

    /// Every return still waiting on the store's money, the one that has been out longest first.
    private var refundsAwaiting: [Purchase] {
        purchases.filter { $0.isAwaitingRefund }.sorted { lhs, rhs in
            switch (lhs.returnedAt, rhs.returnedAt) {
            case let (left?, right?):
                return left < right
            case (.some, .none):
                return true
            case (.none, .some):
                return false
            case (.none, .none):
                return lhs.price > rhs.price
            }
        }
    }

    private var refundsOwed: Double {
        refundsAwaiting.reduce(0) { $0 + $1.price }
    }

    private var refundsCountLine: String {
        refundsAwaiting.count == 1 ? "across 1 return" : "across \(refundsAwaiting.count) returns"
    }

    /// The return that has been out longest, or the dearest one while nothing has gone back yet.
    private var refundsLongest: Purchase? {
        refundsAwaiting.first
    }

    private var refundsWaitLine: String {
        let waits = refundsAwaiting.compactMap { $0.refundWaitDays }
        guard let longest = waits.max() else {
            return "Nothing sent back yet"
        }
        switch longest {
        case 0: return "Longest wait: sent today"
        case 1: return "Longest wait: 1 day"
        default: return "Longest wait: \(longest) days"
        }
    }

    private func refundsLongestLine(_ purchase: Purchase) -> String? {
        let item = purchase.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let store = purchase.store.trimmingCharacters(in: .whitespacesAndNewlines)

        switch (item.isEmpty, store.isEmpty) {
        case (true, true): return nil
        case (false, true): return "Waiting longest: \(item)"
        case (true, false): return "Waiting longest: \(store)"
        case (false, false): return "Waiting longest: \(item) · \(store)"
        }
    }

    private var refundsAccessibilityLabel: String {
        guard !refundsAwaiting.isEmpty else {
            return "Owed by stores. No refunds outstanding."
        }

        var parts = ["\(currency(refundsOwed)) owed by stores", refundsCountLine, refundsWaitLine]
        if let longest = refundsLongest, let line = refundsLongestLine(longest) {
            parts.append(line)
        }
        return parts.joined(separator: ", ") + "."
    }

    private var dueSoonCount: Int {
        purchases.filter { purchase in
            let days = daysLeft(for: purchase)
            return days >= 0 && days <= 7
        }.count
    }

    private var closestDays: Int? {
        returnable.map { daysLeft(for: $0) }.min()
    }

    private var closestText: String {
        guard let closestDays else { return "—" }
        switch closestDays {
        case 0: return "Today"
        case 1: return "1 day"
        default: return "\(closestDays) days"
        }
    }

    private var closestTint: Color {
        guard let closest = returnable.min(by: { daysLeft(for: $0) < daysLeft(for: $1) }) else {
            return Color.secondary
        }
        return closest.countdown.color
    }

    private var averagePrice: Double {
        guard !purchases.isEmpty else { return 0 }
        return purchases.reduce(0) { $0 + $1.price } / Double(purchases.count)
    }

    private var thisMonth: [Purchase] {
        purchases.filter { calendar.isDate($0.purchaseDate, equalTo: Date(), toGranularity: .month) }
    }

    private var thisMonthTotal: Double {
        thisMonth.reduce(0) { $0 + $1.price }
    }

    private var monthName: String {
        Date().formatted(.dateTime.month(.wide))
    }

    private var topStoreTotal: Double {
        storeTotals.first?.total ?? 0
    }

    // MARK: - Monthly grouping

    private struct MonthBucket: Identifiable {
        let start: Date
        let total: Double
        let count: Int

        var id: Date { start }

        /// The single letter the chart shows under the bar.
        var initial: String { start.formatted(.dateTime.month(.narrow)) }

        var name: String { start.formatted(.dateTime.month(.wide)) }
    }

    /// The last six months, oldest first, each carrying what was spent in it.
    private var monthBuckets: [MonthBucket] {
        let components = calendar.dateComponents([.year, .month], from: Date())
        let currentStart = calendar.date(from: components) ?? startOfToday

        let starts: [Date] = (0..<6).reversed().compactMap { offset in
            calendar.date(byAdding: .month, value: -offset, to: currentStart)
        }

        return starts.map { start in
            let items = purchases.filter { calendar.isDate($0.purchaseDate, equalTo: start, toGranularity: .month) }
            return MonthBucket(
                start: start,
                total: items.reduce(0) { $0 + $1.price },
                count: items.count
            )
        }
    }

    // MARK: - Store grouping

    private struct StoreTotal: Identifiable {
        let store: String
        let total: Double
        let count: Int
        let status: PurchaseStatus

        var id: String { store }
    }

    private var storeTotals: [StoreTotal] {
        let groups = Dictionary(grouping: returnable) { purchase -> String in
            let trimmed = purchase.store.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "Unknown store" : trimmed
        }

        return groups
            .map { store, items in
                StoreTotal(
                    store: store,
                    total: items.reduce(0) { $0 + $1.price },
                    count: items.count,
                    status: dominantStatus(of: items)
                )
            }
            .sorted { lhs, rhs in
                if lhs.total == rhs.total {
                    return lhs.store.localizedStandardCompare(rhs.store) == .orderedAscending
                }
                return lhs.total > rhs.total
            }
    }

    /// The status holding most of a store's returnable value, so repeated status colours carry meaning.
    private func dominantStatus(of items: [Purchase]) -> PurchaseStatus {
        var totals: [PurchaseStatus: Double] = [:]
        for item in items {
            totals[item.status, default: 0] += item.price
        }

        var best = PurchaseStatus.decide
        var bestTotal = -1.0
        for status in PurchaseStatus.allCases {
            let total = totals[status] ?? 0
            if total > bestTotal {
                best = status
                bestTotal = total
            }
        }
        return best
    }

    // MARK: - Helpers

    private var startOfToday: Date {
        calendar.startOfDay(for: Date())
    }

    private func daysLeft(for purchase: Purchase) -> Int {
        calendar.dateComponents(
            [.day],
            from: startOfToday,
            to: calendar.startOfDay(for: purchase.deadline)
        ).day ?? 0
    }

    private func currency(_ amount: Double) -> String {
        amount.formatted(.currency(code: "USD"))
    }
}

#Preview {
    InsightsView()
        .modelContainer(for: Purchase.self, inMemory: true)
}
