//
//  HomeView.swift
//  ReturnClock
//

import SwiftUI
import SwiftData

/// How the Home list is arranged, kept in the settings store so the app remembers the user's choice.
enum HomeGrouping: String, CaseIterable, Identifiable {
    case deadline
    case store

    static let defaultValue = HomeGrouping.deadline
    static let defaultsKey = "returnClockHomeGrouping"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .deadline: return "By deadline"
        case .store: return "By store"
        }
    }

    var icon: String {
        switch self {
        case .deadline: return "clock"
        case .store: return "storefront"
        }
    }
}

struct HomeView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Purchase.deadline, order: .forward) private var purchases: [Purchase]

    @AppStorage(HomeGrouping.defaultsKey) private var grouping: HomeGrouping = HomeGrouping.defaultValue

    @State private var showingAddForm = false
    @State private var showingCalendar = false
    @State private var showingRefunds = false
    @State private var showingAlerts = false
    @State private var purchaseToEdit: Purchase?
    @State private var purchaseToDelete: Purchase?

    /// Everything still on Home: a record put away in the Archive leaves the list.
    private var homePurchases: [Purchase] { purchases.filter { !$0.isArchived } }

    private var openCount: Int { homePurchases.count }

    /// The purchases still waiting on a deadline: a return whose refund already arrived is settled.
    private var openPurchases: [Purchase] { homePurchases.filter { !$0.isRefundSettled } }

    /// Returns that are done with: sent back and refunded.
    private var settledPurchases: [Purchase] { homePurchases.filter { $0.isRefundSettled } }

    /// Returns that are still waiting on money from the store.
    private var refundsPendingCount: Int { homePurchases.filter { $0.isAwaitingRefund }.count }

    private let bellTint = Color(red: 0.3, green: 0.45, blue: 0.75)
    private let settledTint = Color(red: 0.25, green: 0.6, blue: 0.35)

    private var pendingReminderCount: Int {
        NotificationManager.pendingReminderCount(for: homePurchases)
    }

    private func count(for status: PurchaseStatus) -> Int {
        homePurchases.filter { $0.status == status }.count
    }

    var body: some View {
        NavigationStack {
            Group {
                if homePurchases.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        LazyVStack(spacing: 14) {
                            summaryPills
                            reminderBadge
                            refundsPill
                            openSection
                            settledSection
                        }
                        .padding(.horizontal)
                        .padding(.bottom, 24)
                    }
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("ReturnClock")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showingCalendar = true
                    } label: {
                        Image(systemName: "calendar")
                            .font(.title3)
                    }
                    .accessibilityLabel("Browse deadlines on a calendar")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("Group purchases", selection: $grouping) {
                            ForEach(HomeGrouping.allCases) { option in
                                Label(option.label, systemImage: option.icon)
                                    .tag(option)
                            }
                        }
                    } label: {
                        Image(systemName: "line.3.horizontal.decrease")
                            .font(.title3)
                    }
                    .accessibilityLabel("Group purchases")
                    .accessibilityValue(grouping.label)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingAddForm = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                    }
                    .accessibilityLabel("Add purchase")
                }
            }
            .navigationDestination(isPresented: $showingCalendar) {
                CalendarView()
            }
            .navigationDestination(isPresented: $showingRefunds) {
                RefundsView()
            }
            .navigationDestination(isPresented: $showingAlerts) {
                AlertsScheduleView()
            }
            .sheet(isPresented: $showingAddForm) {
                PurchaseFormView(purchase: nil)
            }
            .sheet(item: $purchaseToEdit) { purchase in
                PurchaseFormView(purchase: purchase)
            }
            .confirmationDialog(
                "Delete this purchase?",
                isPresented: Binding(
                    get: { purchaseToDelete != nil },
                    set: { if !$0 { purchaseToDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Delete Purchase", role: .destructive) {
                    if let purchase = purchaseToDelete {
                        delete(purchase)
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The record and its reminder will be removed.")
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Color(red: 0.88, green: 0.32, blue: 0.25).opacity(0.1))
                    .frame(width: 96, height: 96)
                Image(systemName: "alarm")
                    .font(.system(size: 40, weight: .medium))
                    .foregroundStyle(Color(red: 0.88, green: 0.32, blue: 0.25))
            }
            Text("No purchases yet")
                .font(.title3.weight(.semibold))
            Text("Add something you bought and we'll keep an eye on the return window for you.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            Button {
                showingAddForm = true
            } label: {
                Label("Add Your First Purchase", systemImage: "plus")
                    .font(.headline)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(Color(red: 0.88, green: 0.32, blue: 0.25))
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
            }
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var summaryPills: some View {
        HStack(spacing: 10) {
            summaryPill(PurchaseStatus.decide, count: count(for: .decide))
            summaryPill(PurchaseStatus.returning, count: count(for: .returning))
            summaryPill(PurchaseStatus.warranty, count: count(for: .warranty))
        }
        .padding(.top, 4)
    }

    private func summaryPill(_ status: PurchaseStatus, count: Int) -> some View {
        HStack(spacing: 6) {
            Image(systemName: status.icon)
                .font(.caption2.weight(.semibold))
            Text(status.label)
                .font(.caption.weight(.semibold))
            Text("\(count)")
                .font(.caption.weight(.bold))
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .background(.white.opacity(0.6))
                .clipShape(Capsule())
        }
        .foregroundStyle(status.color)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(status.color.opacity(0.12))
        .clipShape(Capsule())
    }

    private var reminderBadge: some View {
        let count = pendingReminderCount
        let hasReminders = count > 0

        return Button {
            showingAlerts = true
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(hasReminders ? bellTint.opacity(0.14) : Color(uiColor: .tertiarySystemFill))
                        .frame(width: 34, height: 34)
                    Image(systemName: hasReminders ? "bell.badge.fill" : "bell.slash")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(hasReminders ? bellTint : Color.secondary)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(count == 1 ? "1 reminder pending" : "\(count) reminders pending")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(hasReminders ? Color.primary : Color.secondary)
                    Text(hasReminders ? "Alerts fire at 9:00 on the morning you chose" : "Nothing scheduled right now")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }

                Spacer(minLength: 0)

                Text("\(count)")
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(hasReminders ? Color.white : Color.secondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(
                        hasReminders ? bellTint : Color(uiColor: .tertiarySystemFill),
                        in: Capsule()
                    )

                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color(uiColor: .secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(count == 1 ? "1 reminder pending" : "\(count) reminders pending")
        .accessibilityHint("Opens every alert that is scheduled")
    }

    /// A quiet count of the returns still waiting on money, which opens the full list when tapped.
    private var refundsPill: some View {
        let count = refundsPendingCount
        let isWaiting = count > 0

        return HStack(spacing: 0) {
            Button {
                showingRefunds = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "shippingbox")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(isWaiting ? bellTint : Color.secondary)
                    Text("Refunds pending")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isWaiting ? Color.primary : Color.secondary)
                    Text("\(count)")
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(isWaiting ? Color.white : Color.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(isWaiting ? bellTint : Color(uiColor: .tertiarySystemFill), in: Capsule())
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(count == 1 ? "1 refund pending" : "\(count) refunds pending")
            .accessibilityHint("Opens the refunds still waiting on money")

            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var settledSection: some View {
        if !settledPurchases.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(settledTint)
                    Text("Settled")
                        .font(.subheadline.weight(.semibold))
                    Text("\(settledPurchases.count)")
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(settledTint)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(settledTint.opacity(0.12), in: Capsule())
                    Spacer(minLength: 0)
                }

                ForEach(settledPurchases) { purchase in
                    settledRow(purchase)
                }
            }
            .padding(.top, 6)
        }
    }

    /// A settled return: no countdown left, just the date the money came back.
    private func settledRow(_ purchase: Purchase) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(settledTint.opacity(0.14))
                    .frame(width: 32, height: 32)
                Image(systemName: "checkmark.seal.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(settledTint)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(purchase.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(purchase.store)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                Text(purchase.formattedPrice)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                if let refundedAt = purchase.refundedAt {
                    Text("Refunded \(refundedAt.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .contentShape(Rectangle())
        .onTapGesture { purchaseToEdit = purchase }
        .contextMenu {
            Button {
                purchaseToEdit = purchase
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            if purchase.canArchive {
                Button {
                    archive(purchase)
                } label: {
                    Label("Archive", systemImage: "archivebox")
                }
            }
            Button(role: .destructive) {
                purchaseToDelete = purchase
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(purchase.name) from \(purchase.store), refunded")
    }

    /// The open purchases, either as one list in deadline order or gathered under their store.
    @ViewBuilder
    private var openSection: some View {
        switch grouping {
        case .deadline:
            ForEach(openPurchases) { purchase in
                card(for: purchase)
            }
        case .store:
            ForEach(storeGroups) { group in
                storeSection(group)
            }
        }
    }

    /// The purchases still open, gathered under the store they came from, the stores in name order.
    private var storeGroups: [StoreGroup] {
        Dictionary(grouping: openPurchases) { purchase in
            let trimmed = purchase.store.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "No store" : trimmed
        }
        .map { name, purchases in
            StoreGroup(name: name, purchases: purchases.sorted { $0.deadline < $1.deadline })
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// One store's purchases under a header carrying its name, how many it holds and what they cost.
    private func storeSection(_ group: StoreGroup) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "storefront")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
                    .background(Color(uiColor: .tertiarySystemFill), in: Circle())

                VStack(alignment: .leading, spacing: 1) {
                    Text(group.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text(group.countText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                Text(group.formattedTotal)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }
            .padding(.top, 4)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(group.name), \(group.countText), \(group.formattedTotal)")

            ForEach(group.purchases) { purchase in
                card(for: purchase)
            }
        }
    }

    private func card(for purchase: Purchase) -> some View {
        PurchaseCardView(purchase: purchase)
            .contentShape(Rectangle())
            .onTapGesture { purchaseToEdit = purchase }
            .contextMenu {
                Button {
                    purchaseToEdit = purchase
                } label: {
                    Label("Edit", systemImage: "pencil")
                }
                if purchase.canArchive {
                    Button {
                        archive(purchase)
                    } label: {
                        Label("Archive", systemImage: "archivebox")
                    }
                }
                Button(role: .destructive) {
                    purchaseToDelete = purchase
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
    }

    /// Puts a settled record away, so it leaves Home and waits in the Archive opened from Settings.
    private func archive(_ purchase: Purchase) {
        withAnimation(.snappy(duration: 0.25)) {
            purchase.putInArchive()
        }
    }

    private func delete(_ purchase: Purchase) {
        NotificationManager.cancelReminder(for: purchase)
        NotificationManager.cancelRefundChase(for: purchase)
        NotificationManager.cancelWarrantyReminder(for: purchase)
        if let fileName = purchase.receiptFileName {
            ReceiptPhotoStore.delete(fileName)
        }
        modelContext.delete(purchase)
        try? modelContext.save()
        ReturnClockWidget.reload()
    }
}

/// One store's open purchases, as gathered by the by-store grouping on Home.
private struct StoreGroup: Identifiable {
    let name: String
    let purchases: [Purchase]

    var id: String { name }

    var countText: String {
        purchases.count == 1 ? "1 purchase" : "\(purchases.count) purchases"
    }

    var formattedTotal: String {
        purchases.reduce(0) { $0 + $1.price }.formatted(.currency(code: "USD"))
    }
}

struct PurchaseCardView: View {
    let purchase: Purchase

    var body: some View {
        HStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 2)
                .fill(purchase.countdown.color)
                .frame(width: 5)

            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    if let fileName = purchase.receiptFileName {
                        ReceiptThumbnail(fileName: fileName)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(purchase.name)
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        HStack(spacing: 6) {
                            Image(systemName: "bag")
                                .font(.caption2)
                            Text(purchase.store)
                                .font(.caption)
                            Text("·")
                                .font(.caption)
                            Text(purchase.purchaseDate, style: .date)
                                .font(.caption)
                        }
                        .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(purchase.formattedPrice)
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                }

                HStack {
                    statusChip
                    Spacer()
                    countdownBadge
                }
            }
            .padding(14)
        }
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.05), radius: 6, y: 3)
    }
    private var statusChip: some View {
        Menu {
            ForEach(PurchaseStatus.allCases) { option in
                Button {
                    purchase.status = option
                    NotificationManager.syncReminderWithStatus(for: purchase)
                    NotificationManager.syncRefundChase(for: purchase)
                    try? purchase.modelContext?.save()
                    ReturnClockWidget.reload()
                } label: {
                    if option == purchase.status {
                        Label(option.label, systemImage: "checkmark")
                    } else {
                        Text(option.label)
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: purchase.status.icon)
                    .font(.caption2.weight(.bold))
                Text(purchase.status.label)
                    .font(.caption.weight(.semibold))
            }
            .foregroundStyle(purchase.status.color)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(purchase.status.color.opacity(0.12))
            .clipShape(Capsule())
        }
        .accessibilityLabel("Status: \(purchase.status.label). Tap to change.")
    }

    /// A settled return shows that the money came back instead of a countdown that no longer means anything.
    @ViewBuilder
    private var countdownBadge: some View {
        if purchase.isRefundSettled {
            let settled = Color(red: 0.25, green: 0.6, blue: 0.35)
            HStack(spacing: 5) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.caption2.weight(.bold))
                Text("Refunded")
                    .font(.caption.weight(.semibold))
            }
            .foregroundStyle(settled)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(settled.opacity(0.12), in: Capsule())
        } else {
            HStack(spacing: 5) {
                Image(systemName: "clock.badge.exclamationmark")
                    .font(.caption2.weight(.bold))
                Text(purchase.countdown.text)
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
            }
            .foregroundStyle(purchase.countdown.color)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(purchase.countdown.color.opacity(0.12), in: Capsule())
        }
    }
}


struct ReceiptThumbnail: View {
    let fileName: String
    var size: CGFloat = 46

    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Color(uiColor: .tertiarySystemFill)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.17))
        .overlay {
            RoundedRectangle(cornerRadius: size * 0.17)
                .strokeBorder(.quaternary, lineWidth: 0.5)
        }
        .task {
            guard image == nil else { return }
            image = ReceiptPhotoStore.load(fileName)
        }
        .accessibilityLabel("Receipt thumbnail")
    }
}
