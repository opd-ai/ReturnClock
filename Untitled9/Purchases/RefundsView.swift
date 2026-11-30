//
//  RefundsView.swift
//  ReturnClock
//

import SwiftUI
import SwiftData

/// Every return still waiting on the store's money, in one place, longest wait first.
struct RefundsView: View {
    @Query(sort: \Purchase.deadline, order: .forward) private var purchases: [Purchase]

    @State private var selectedPurchase: Purchase?

    private let accent = Color(red: 0.88, green: 0.32, blue: 0.25)
    private let quietGreen = Color(red: 0.25, green: 0.6, blue: 0.35)
    private let quietAmber = Color(red: 0.78, green: 0.53, blue: 0.10)
    private let notSentTint = Color(uiColor: .systemGray)

    /// Every return still owed money, the one that has been out longest first.
    /// Anything not handed back yet sits at the end, since its wait has not begun.
    private var waitingPurchases: [Purchase] {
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

    private var totalOwed: Double {
        waitingPurchases.reduce(0) { $0 + $1.price }
    }

    private var returnsLine: String {
        waitingPurchases.count == 1 ? "across 1 return" : "across \(waitingPurchases.count) returns"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if waitingPurchases.isEmpty {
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
        .navigationTitle("Refunds")
        .navigationDestination(item: $selectedPurchase) { purchase in
            PurchaseDetailView(purchase: purchase)
        }
    }

    // MARK: Header

    private var headerCard: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(accent.opacity(0.12))
                    .frame(width: 62, height: 62)
                Image(systemName: "shippingbox")
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(accent)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("Still owed by stores")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    waitingCountPill
                }

                Text(totalOwed.formatted(.currency(code: "USD")))
                    .font(.system(size: 40, weight: .bold))
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)

                Text(returnsLine)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .shadow(color: .black.opacity(0.05), radius: 10, y: 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(totalOwed.formatted(.currency(code: "USD"))) still owed by stores, \(returnsLine)")
    }

    private var waitingCountPill: some View {
        Text("\(waitingPurchases.count) waiting")
            .font(.footnote.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(accent)
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(accent.opacity(0.14), in: Capsule())
            .lineLimit(1)
    }

    private var sortedNote: some View {
        Text("Sorted by how long the money has been out")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
            .padding(.top, 4)
    }

    // MARK: Rows

    private var rows: some View {
        VStack(spacing: 12) {
            ForEach(waitingPurchases) { purchase in
                refundRow(purchase)
            }
        }
    }

    private func refundRow(_ purchase: Purchase) -> some View {
        let tint = tintColor(for: purchase)

        return Button {
            selectedPurchase = purchase
        } label: {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    Circle()
                        .fill(tint.opacity(0.16))
                        .frame(width: 26, height: 26)
                    Circle()
                        .fill(tint)
                        .frame(width: 11, height: 11)
                }
                .padding(.top, 2)

                VStack(alignment: .leading, spacing: 3) {
                    Text(purchase.name)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(purchase.store)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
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
                        .foregroundStyle(.primary)
                    waitPill(for: purchase)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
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

    private func waitPill(for purchase: Purchase) -> some View {
        let tint = tintColor(for: purchase)
        let isSent = purchase.returnedAt != nil

        return Text(waitLabel(for: purchase))
            .font(.footnote.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                isSent ? tint.opacity(0.15) : Color(uiColor: .tertiarySystemFill),
                in: Capsule()
            )
            .lineLimit(1)
            .minimumScaleFactor(0.85)
    }

    // MARK: Copy

    private func dateLine(for purchase: Purchase) -> String {
        guard let returnedAt = purchase.returnedAt else {
            return "Not sent back yet"
        }
        return "Sent back \(returnedAt.formatted(.dateTime.day().month(.abbreviated)))"
    }

    private func waitLabel(for purchase: Purchase) -> String {
        guard let days = purchase.refundWaitDays else { return "not sent" }
        switch days {
        case 0: return "sent today"
        case 1: return "waiting 1 day"
        default: return "waiting \(days) days"
        }
    }

    /// Quiet green while the wait is young, amber from two weeks on, red once a month has passed.
    private func tintColor(for purchase: Purchase) -> Color {
        guard let days = purchase.refundWaitDays else { return notSentTint }
        if days < 14 { return quietGreen }
        if days < 30 { return quietAmber }
        return accent
    }

    private func accessibilityLabel(for purchase: Purchase) -> String {
        let price = purchase.formattedPrice
        let stored = "\(purchase.name) from \(purchase.store), \(price)"
        let wait = waitLabel(for: purchase)
        return "\(stored), \(wait). Opens the purchase."
    }

    // MARK: Empty

    private var emptyState: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(quietGreen.opacity(0.12))
                    .frame(width: 88, height: 88)
                Image(systemName: "checkmark.seal")
                    .font(.system(size: 36, weight: .medium))
                    .foregroundStyle(quietGreen)
            }

            Text("No refunds outstanding")
                .font(.title3.weight(.semibold))

            Text("Every return you've sent back has been paid. Anything you mark as sent back will wait here until the money lands.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.vertical, 40)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack {
        RefundsView()
    }
    .modelContainer(for: Purchase.self, inMemory: true)
}
