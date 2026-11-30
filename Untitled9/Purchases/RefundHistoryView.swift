//
//  RefundHistoryView.swift
//  ReturnClock
//

import SwiftUI
import SwiftData

/// Every refund the stores have paid back, the newest money first.
struct RefundHistoryView: View {
    @Query(sort: \Purchase.deadline, order: .forward) private var purchases: [Purchase]

    @State private var selectedPurchase: Purchase?

    private let accent = Color(red: 0.88, green: 0.32, blue: 0.25)
    private let quietGreen = Color(red: 0.16, green: 0.56, blue: 0.31)
    private let cardBackground = Color(uiColor: .secondarySystemGroupedBackground)

    /// Every purchase whose money has landed, the one that landed most recently first.
    private var settledRefunds: [Purchase] {
        purchases
            .filter { $0.refundedAt != nil }
            .sorted { lhs, rhs in
                let left = lhs.refundedAt ?? .distantPast
                let right = rhs.refundedAt ?? .distantPast
                if left == right { return lhs.price > rhs.price }
                return left > right
            }
    }

    private var recoveredTotal: Double {
        settledRefunds.reduce(0) { $0 + $1.price }
    }

    private var refundsLine: String {
        settledRefunds.count == 1 ? "across 1 refund" : "across \(settledRefunds.count) refunds"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if settledRefunds.isEmpty {
                    emptyState
                } else {
                    headerCard
                    sortedNote
                    rows
                }
            }
            .padding(.horizontal)
            .padding(.top, 6)
            .padding(.bottom, 28)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Refund History")
        .navigationDestination(item: $selectedPurchase) { purchase in
            PurchaseDetailView(purchase: purchase)
        }
    }

    // MARK: Header

    private var headerCard: some View {
        HStack(alignment: .top, spacing: 16) {
            ZStack {
                Circle()
                    .fill(accent.opacity(0.12))
                    .frame(width: 58, height: 58)
                Image(systemName: "shippingbox")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(accent)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("Recovered so far")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Text(currency(recoveredTotal))
                    .font(.system(size: 40, weight: .bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())

                Text(refundsLine)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let longestLine {
                    Text(longestLine)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .shadow(color: .black.opacity(0.05), radius: 10, y: 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(headerAccessibilityLabel)
    }

    private var sortedNote: some View {
        Text("Newest refund first")
            .font(.caption.weight(.semibold))
            .textCase(.uppercase)
            .tracking(0.6)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
            .padding(.top, 4)
    }

    // MARK: Rows

    private var rows: some View {
        VStack(spacing: 12) {
            ForEach(settledRefunds) { purchase in
                refundRow(purchase)
            }
        }
    }

    private func refundRow(_ purchase: Purchase) -> some View {
        Button {
            selectedPurchase = purchase
        } label: {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(purchase.name)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if let store = storeName(for: purchase) {
                        Text(store)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Text(dateLine(for: purchase))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 8) {
                    Text(purchase.formattedPrice)
                        .font(.headline)
                        .monospacedDigit()
                        .foregroundStyle(quietGreen)
                        .lineLimit(1)

                    if let waitLabel = waitLabel(for: purchase) {
                        Text(waitLabel)
                            .font(.footnote.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(quietGreen)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(quietGreen.opacity(0.15), in: Capsule())
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.04), radius: 6, y: 3)
        .contextMenu {
            Button {
                selectedPurchase = purchase
            } label: {
                Label("Open", systemImage: "arrow.up.forward")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel(for: purchase))
        .accessibilityAddTraits(.isButton)
    }

    // MARK: Copy

    private func storeName(for purchase: Purchase) -> String? {
        let trimmed = purchase.store.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func dateLine(for purchase: Purchase) -> String {
        guard let refundedAt = purchase.refundedAt else { return "Refund received" }
        return "Refunded \(refundedAt.formatted(.dateTime.day().month(.abbreviated)))"
    }

    private func waitLabel(for purchase: Purchase) -> String? {
        guard let days = daysToRefund(for: purchase) else { return nil }
        switch days {
        case 0: return "same day"
        case 1: return "waited 1 day"
        default: return "waited \(days) days"
        }
    }

    /// The whole days between the item going back and the money arriving.
    /// A return stamped without a sent-back date counts from the day of purchase.
    private func daysToRefund(for purchase: Purchase) -> Int? {
        guard let refundedAt = purchase.refundedAt else { return nil }
        let calendar = Calendar.current
        let from = calendar.startOfDay(for: purchase.returnedAt ?? purchase.purchaseDate)
        let to = calendar.startOfDay(for: refundedAt)
        return max(0, calendar.dateComponents([.day], from: from, to: to).day ?? 0)
    }

    private var longestWaitDays: Int? {
        settledRefunds.compactMap { daysToRefund(for: $0) }.max()
    }

    private var longestLine: String? {
        guard let longestWaitDays else { return nil }
        switch longestWaitDays {
        case 0: return "longest wait same day"
        case 1: return "longest wait 1 day"
        default: return "longest wait \(longestWaitDays) days"
        }
    }

    private var headerAccessibilityLabel: String {
        var parts = ["\(currency(recoveredTotal)) recovered so far", refundsLine]
        if let longestLine {
            parts.append(longestLine)
        }
        return parts.joined(separator: ", ") + "."
    }

    private func accessibilityLabel(for purchase: Purchase) -> String {
        var parts = [purchase.name]
        if let store = storeName(for: purchase) {
            parts.append("from \(store)")
        }
        parts.append("\(purchase.formattedPrice) recovered")
        parts.append(dateLine(for: purchase))
        if let waitLabel = waitLabel(for: purchase) {
            parts.append(waitLabel)
        }
        return parts.joined(separator: ", ") + ". Opens the purchase."
    }

    // MARK: Empty

    private var emptyState: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(quietGreen.opacity(0.14))
                    .frame(width: 64, height: 64)
                Image(systemName: "checkmark")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(quietGreen)
            }
            .padding(.bottom, 2)

            Text("No refunds back yet")
                .font(.headline)

            Text("Once a store pays you back, it lands here.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.vertical, 28)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .shadow(color: .black.opacity(0.05), radius: 10, y: 4)
        .accessibilityElement(children: .combine)
    }

    private func currency(_ amount: Double) -> String {
        amount.formatted(.currency(code: "USD"))
    }
}

#Preview {
    NavigationStack {
        RefundHistoryView()
    }
    .modelContainer(for: Purchase.self, inMemory: true)
}
