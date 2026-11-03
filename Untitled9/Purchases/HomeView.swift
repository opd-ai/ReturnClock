//
//  HomeView.swift
//  ReturnClock
//

import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Purchase.deadline, order: .forward) private var purchases: [Purchase]

    @State private var showingAddForm = false
    @State private var purchaseToEdit: Purchase?
    @State private var purchaseToDelete: Purchase?

    private var openCount: Int { purchases.count }

    private func count(for status: PurchaseStatus) -> Int {
        purchases.filter { $0.status == status }.count
    }

    var body: some View {
        NavigationStack {
            Group {
                if purchases.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        LazyVStack(spacing: 14) {
                            summaryPills
                            cards
                        }
                        .padding(.horizontal)
                        .padding(.bottom, 24)
                    }
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("ReturnClock")
            .toolbar {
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

    private var cards: some View {
        ForEach(purchases) { purchase in
            PurchaseCardView(purchase: purchase)
                .contentShape(Rectangle())
                .onTapGesture { purchaseToEdit = purchase }
                .contextMenu {
                    Button {
                        purchaseToEdit = purchase
                    } label: {
                        Label("Edit", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        purchaseToDelete = purchase
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
        }
    }

    private func delete(_ purchase: Purchase) {
        NotificationManager.cancelReminder(for: purchase)
        if let fileName = purchase.receiptFileName {
            ReceiptPhotoStore.delete(fileName)
        }
        modelContext.delete(purchase)
        try? modelContext.save()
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
                    try? purchase.modelContext?.save()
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

    private var countdownBadge: some View {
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
        .background(purchase.countdown.color.opacity(0.12))
        .clipShape(Capsule())
    }
}


struct ReceiptThumbnail: View {
    let fileName: String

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
        .frame(width: 46, height: 46)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(.quaternary, lineWidth: 0.5)
        }
        .task {
            guard image == nil else { return }
            image = ReceiptPhotoStore.load(fileName)
        }
        .accessibilityLabel("Receipt thumbnail")
    }
}
