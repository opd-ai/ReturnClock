//
//  ArchiveView.swift
//  ReturnClock
//

import SwiftUI
import SwiftData

/// Every settled record the user put away: a purchase they kept, or a return whose refund arrived.
/// Nothing is deleted here, so a swipe puts a record back on Home.
struct ArchiveView: View {
    @Query(sort: \Purchase.deadline, order: .forward) private var purchases: [Purchase]

    @State private var selectedPurchase: Purchase?

    private let badgeGreen = Color(red: 0.13, green: 0.62, blue: 0.33)
    private let quietGreen = Color(red: 0.25, green: 0.6, blue: 0.35)
    private let keptTeal = Color(red: 0.13, green: 0.5, blue: 0.6)
    private let cardBackground = Color(uiColor: .secondarySystemGroupedBackground)

    /// The records put away, the one archived most recently first.
    private var archived: [Purchase] {
        purchases
            .filter { $0.isArchived }
            .sorted { lhs, rhs in
                let left = lhs.archivedAt ?? .distantPast
                let right = rhs.archivedAt ?? .distantPast
                if left == right {
                    return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
                }
                return left > right
            }
    }

    private var archivedTotal: Double {
        archived.reduce(0) { $0 + $1.price }
    }

    private var totalText: String {
        archivedTotal.formatted(.currency(code: "USD").precision(.fractionLength(0)))
    }

    private var recordsLine: String {
        let count = archived.count
        let records = count == 1 ? "1 record" : "\(count) records"
        guard let oldest = archived.compactMap({ $0.archivedAt }).min() else { return records }
        return "\(records) · oldest from \(oldest.formatted(.dateTime.month(.wide)))"
    }

    var body: some View {
        List {
            if archived.isEmpty {
                emptyState
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
            } else {
                headerCard
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 2, trailing: 16))

                Section {
                    ForEach(archived) { purchase in
                        row(for: purchase)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button {
                                    putBack(purchase)
                                } label: {
                                    Label("Put back", systemImage: "arrow.uturn.backward")
                                }
                                .tint(quietGreen)
                            }
                    }
                } header: {
                    Text("Archived")
                        .font(.caption.weight(.semibold))
                        .tracking(0.6)
                        .foregroundStyle(.secondary)
                }

                Text("Swipe a record to put it back on Home.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 6)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 28, trailing: 16))
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Archive")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $selectedPurchase) { purchase in
            PurchaseDetailView(purchase: purchase)
        }
    }

    // MARK: Header

    private var headerCard: some View {
        HStack(alignment: .center, spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 18)
                    .fill(badgeGreen.opacity(0.16))
                    .frame(width: 66, height: 66)
                Image(systemName: "archivebox.fill")
                    .font(.system(size: 27, weight: .medium))
                    .foregroundStyle(badgeGreen)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("Settled purchases")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Text(totalText)
                    .font(.system(size: 40, weight: .bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())

                Text(recordsLine)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .shadow(color: .black.opacity(0.05), radius: 10, y: 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(totalText) in settled purchases, \(recordsLine).")
    }

    // MARK: Rows

    private func row(for purchase: Purchase) -> some View {
        Button {
            selectedPurchase = purchase
        } label: {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(purchase.name)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Text(detailLine(for: purchase))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 6) {
                    settlementPill(for: purchase)

                    if let day = purchase.archivedDayText {
                        Text("Archived \(day)")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .shadow(color: .black.opacity(0.04), radius: 6, y: 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                selectedPurchase = purchase
            } label: {
                Label("Open", systemImage: "arrow.up.forward")
            }
            Button {
                putBack(purchase)
            } label: {
                Label("Put back on Home", systemImage: "arrow.uturn.backward")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel(for: purchase))
        .accessibilityAddTraits(.isButton)
    }

    private func detailLine(for purchase: Purchase) -> String {
        let store = purchase.store.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !store.isEmpty else { return purchase.settlementDetail }
        return "\(store) · \(purchase.settlementDetail)"
    }

    private func settlementPill(for purchase: Purchase) -> some View {
        let tint = purchase.isRefundSettled ? quietGreen : keptTeal
        let title = purchase.isRefundSettled ? "Refunded" : "Kept"

        return Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(tint.opacity(0.15), in: Capsule())
    }

    private func accessibilityLabel(for purchase: Purchase) -> String {
        var parts = [purchase.name]
        let store = purchase.store.trimmingCharacters(in: .whitespacesAndNewlines)
        if !store.isEmpty { parts.append("from \(store)") }
        parts.append(purchase.settlementTitle)
        if let day = purchase.archivedDayText { parts.append("archived \(day)") }
        return parts.joined(separator: ", ") + ". Swipe to put it back on Home."
    }

    // MARK: Empty

    private var emptyState: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(badgeGreen.opacity(0.14))
                    .frame(width: 64, height: 64)
                Image(systemName: "archivebox")
                    .font(.system(size: 25, weight: .semibold))
                    .foregroundStyle(badgeGreen)
            }
            .padding(.bottom, 2)

            Text("Nothing archived yet")
                .font(.headline)

            Text("A purchase you kept, or a return whose refund has arrived, can be archived from its detail or its menu on Home. It leaves Home but stays here, stays searchable and travels in your backup.")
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

    // MARK: Actions

    /// Puts a record back on Home, with whatever alert its status still calls for.
    private func putBack(_ purchase: Purchase) {
        withAnimation(.snappy(duration: 0.25)) {
            purchase.bringBackFromArchive()
        }
    }
}

// MARK: - Putting a settled record away

extension Purchase {
    /// Puts a settled record in the Archive: the day is stamped and the alerts it no longer needs are cleared.
    func putInArchive() {
        archivedAt = Date()
        snoozedUntil = nil
        refundChaseUntil = nil
        NotificationManager.cancelReminder(for: self)
        NotificationManager.cancelRefundChase(for: self)
        NotificationManager.cancelWarrantyReminder(for: self)
        try? modelContext?.save()
        ReturnClockWidget.reload()
        ArchiveAlerts.refreshDigest()
    }

    /// Puts an archived record back on Home, with the reminders its status still calls for.
    func bringBackFromArchive() {
        archivedAt = nil
        NotificationManager.syncReminderWithStatus(for: self)
        NotificationManager.syncRefundChase(for: self)
        try? modelContext?.save()
        ReturnClockWidget.reload()
        ArchiveAlerts.refreshDigest()
    }
}

/// Keeps the digest mornings already scheduled in step with what is still on Home.
enum ArchiveAlerts {
    static func refreshDigest() {
        guard WeeklyDigestSetting.isEnabled else { return }

        Task { @MainActor in
            let context = PurchaseStore.shared.mainContext
            let purchases = (try? context.fetch(FetchDescriptor<Purchase>())) ?? []
            await NotificationManager.scheduleWeeklyDigest(for: purchases)
        }
    }
}

#Preview {
    NavigationStack {
        ArchiveView()
    }
    .modelContainer(for: Purchase.self, inMemory: true)
}
