//
//  PurchaseDetailView.swift
//  ReturnClock
//

import SwiftUI
import SwiftData
import UIKit

struct PurchaseDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let purchase: Purchase

    @State private var showingEdit = false
    @State private var showingDeleteDialog = false
    @State private var showingPhoto = false
    @State private var showingTrackingEditor = false
    @State private var didCopyTracking = false
    @State private var copyResetTask: Task<Void, Never>?
    @State private var didDelete = false

    private let accent = Color(red: 0.88, green: 0.32, blue: 0.25)
    private let cool = Color(red: 0.3, green: 0.45, blue: 0.75)
    private let settledTint = Color(red: 0.25, green: 0.6, blue: 0.35)

    var body: some View {
        if didDelete {
            Color(uiColor: .systemGroupedBackground)
                .ignoresSafeArea()
        } else {
            content
        }
    }

    private var content: some View {
        ScrollView {
            VStack(spacing: 16) {
                headerCard
                if purchase.receiptFileName != nil {
                    receiptCard
                }
                statusCard
                warrantyCard
                returnProgressCard
                detailsCard
                if !purchase.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    noteCard
                }
                archiveCard
                deleteButton
            }
            .padding(.horizontal)
            .padding(.vertical, 16)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(purchase.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { showingEdit = true }
                    .fontWeight(.semibold)
            }
        }
        .sheet(isPresented: $showingEdit) {
            PurchaseFormView(purchase: purchase)
        }
        .sheet(isPresented: $showingTrackingEditor) {
            TrackingNumberEditor(initialValue: purchase.trackingLabel ?? "") { value in
                purchase.trackingNumber = value
                try? modelContext.save()
            }
        }
        .fullScreenCover(isPresented: $showingPhoto) {
            if let fileName = purchase.receiptFileName,
               let image = ReceiptPhotoStore.load(fileName) {
                ReceiptPhotoViewer(image: image)
            }
        }
        .confirmationDialog(
            "Delete this purchase?",
            isPresented: $showingDeleteDialog,
            titleVisibility: .visible
        ) {
            Button("Delete Purchase", role: .destructive) { delete() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The record and its reminder will be removed.")
        }
    }

    // MARK: Cards

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(purchase.store.uppercased())
                        .font(.caption2.weight(.bold))
                        .tracking(0.6)
                        .foregroundStyle(.secondary)
                    Text(purchase.name)
                        .font(.title2.weight(.bold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Text(purchase.formattedPrice)
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
            }

            HStack(spacing: 8) {
                if purchase.isRefundSettled {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.caption.weight(.bold))
                        Text("Settled")
                            .font(.subheadline.weight(.bold))
                    }
                    .foregroundStyle(settledTint)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(settledTint.opacity(0.12), in: Capsule())
                    .accessibilityLabel("Return settled, refund received")
                } else {
                    HStack(spacing: 6) {
                        Image(systemName: "clock.badge.exclamationmark")
                            .font(.caption.weight(.bold))
                        Text(purchase.countdown.text)
                            .font(.subheadline.weight(.bold))
                            .monospacedDigit()
                    }
                    .foregroundStyle(purchase.countdown.color)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(purchase.countdown.color.opacity(0.12), in: Capsule())
                }

                HStack(spacing: 6) {
                    Image(systemName: purchase.status.icon)
                        .font(.caption.weight(.bold))
                    Text(purchase.status.label)
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(purchase.status.color)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(purchase.status.color.opacity(0.12), in: Capsule())

                Spacer(minLength: 0)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.05), radius: 8, y: 4)
    }

    private var receiptCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            cardTitle("Receipt")
            if let fileName = purchase.receiptFileName {
                Button {
                    showingPhoto = true
                } label: {
                    HStack(spacing: 12) {
                        ReceiptThumbnail(fileName: fileName, size: 56)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Receipt photo")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                            Text("Tap to view full size")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("View receipt photo full size")
            }
        }
        .cardBackground()
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            cardTitle("Status")
            HStack(spacing: 6) {
                ForEach(PurchaseStatus.allCases) { option in
                    statusButton(option)
                }
            }
        }
        .cardBackground()
    }

    private func statusButton(_ option: PurchaseStatus) -> some View {
        let isSelected = purchase.status == option
        return Button {
            withAnimation(.snappy(duration: 0.2)) {
                purchase.status = option
                NotificationManager.syncReminderWithStatus(for: purchase)
                NotificationManager.syncRefundChase(for: purchase)
                try? modelContext.save()
                ReturnClockWidget.reload()
            }
        } label: {
            VStack(spacing: 5) {
                Image(systemName: option.icon)
                    .font(.caption.weight(.bold))
                Text(option.label)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isSelected ? Color.white : option.color)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(
                isSelected ? option.color : option.color.opacity(0.12),
                in: RoundedRectangle(cornerRadius: 12)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Set status to \(option.label)")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    // MARK: Warranty

    /// The cover that starts after the return window and runs on past it: the day it ends and how much is left.
    @ViewBuilder
    private var warrantyCard: some View {
        if let warrantyEnd = purchase.warrantyEnd, let countdown = purchase.warrantyCountdown {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: "shield")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(countdown.color)
                        .frame(width: 30, height: 30)
                        .background(countdown.color.opacity(0.12), in: Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Warranty ends")
                            .font(.subheadline.weight(.semibold))
                        Text(warrantyEnd.formatted(date: .abbreviated, time: .omitted))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 8)

                    Text(countdown.text)
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(countdown.color)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(countdown.color.opacity(0.12), in: Capsule())
                }

                Text(warrantyNote(countdown))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .cardBackground()
        }
    }

    private func warrantyNote(_ countdown: WarrantyCountdown) -> String {
        if countdown.isExpired {
            let past = abs(countdown.days)
            let ago = past == 1 ? "yesterday" : "\(past) days ago"
            return "The cover ran out \(ago). Keep the receipt in case something goes wrong with it."
        }
        if purchase.status == .keep {
            return "A purchase you're keeping gets no warranty reminder. Set the status to Decide to be reminded before the cover runs out."
        }
        let lead = ReminderLeadTime.label(for: purchase.reminderDaysBefore)
        return "A reminder lands at 9:00 on the morning \(lead) the cover ends."
    }

    // MARK: Return progress

    /// The two steps of a return, shown only while the purchase is on its way back: it went out, and the money came in.
    @ViewBuilder
    private var returnProgressCard: some View {
        if purchase.status == .returning {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 6) {
                    Image(systemName: "shippingbox")
                        .font(.caption.weight(.bold))
                    Text("Return progress")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(.secondary)

                HStack(alignment: .top, spacing: 0) {
                    progressStep(
                        title: "Sent back",
                        icon: "shippingbox",
                        date: purchase.returnedAt,
                        tint: cool,
                        isReachable: true,
                        action: toggleSentBack
                    )

                    connector(filled: purchase.returnedAt != nil)

                    progressStep(
                        title: "Refund received",
                        icon: "checkmark.seal",
                        date: purchase.refundedAt,
                        tint: settledTint,
                        isReachable: purchase.returnedAt != nil,
                        action: toggleRefundReceived
                    )
                }

                if purchase.returnedAt != nil {
                    trackingRow
                }

                Text(progressNote)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .cardBackground()
        }
    }

    /// The parcel's tracking number: one line the user can copy, or a quiet invitation while none is saved.
    @ViewBuilder
    private var trackingRow: some View {
        if let tracking = purchase.trackingLabel {
            HStack(spacing: 10) {
                Button {
                    showingTrackingEditor = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "barcode")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(cool)
                        Text(tracking)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Track with \(tracking). Tap to edit.")

                Button {
                    copyTracking(tracking)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: didCopyTracking ? "checkmark" : "doc.on.doc")
                            .font(.caption.weight(.bold))
                        Text(didCopyTracking ? "Copied" : "Copy")
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(didCopyTracking ? settledTint : cool)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background((didCopyTracking ? settledTint : cool).opacity(0.14), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(didCopyTracking ? "Tracking number copied" : "Copy tracking number")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12))
        } else {
            Button {
                showingTrackingEditor = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "barcode")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(cool)
                    Text("Add a tracking number")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(cool)
                    Spacer(minLength: 0)
                    Image(systemName: "plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(cool)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(cool.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add a tracking number for this return")
        }
    }

    private func copyTracking(_ value: String) {
        UIPasteboard.general.string = value
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        copyResetTask?.cancel()
        withAnimation(.snappy(duration: 0.2)) { didCopyTracking = true }
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            withAnimation(.snappy(duration: 0.2)) { didCopyTracking = false }
        }
    }

    private func progressStep(
        title: String,
        icon: String,
        date: Date?,
        tint: Color,
        isReachable: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let isDone = date != nil
        let label = date.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "Not yet"
        let foreground = isDone ? Color.white : (isReachable ? tint : Color.secondary)
        let background = isDone
            ? tint
            : (isReachable ? tint.opacity(0.12) : Color(uiColor: .tertiarySystemFill))

        return Button(action: action) {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(background)
                        .frame(width: 42, height: 42)
                    Image(systemName: isDone ? "checkmark" : icon)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(foreground)
                }

                VStack(spacing: 2) {
                    Text(title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isReachable ? Color.primary : Color.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(label)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isReachable)
        .accessibilityLabel(date == nil ? "\(title), not marked yet" : "\(title), \(label). Tap again to undo.")
    }

    private func connector(filled: Bool) -> some View {
        Rectangle()
            .fill(filled ? cool.opacity(0.45) : Color(uiColor: .tertiarySystemFill))
            .frame(width: 24, height: 2)
            .padding(.top, 20)
    }

    private var progressNote: String {
        if let refundedAt = purchase.refundedAt {
            return "Refund received on \(refundedAt.formatted(date: .abbreviated, time: .omitted)). This return is settled, so its deadline no longer counts."
        }
        if let returnedAt = purchase.returnedAt {
            return "Sent back on \(returnedAt.formatted(date: .abbreviated, time: .omitted)). Mark the second step when the money lands. Tap a step again to undo it."
        }
        return "Mark the day you hand it back, then the day the refund arrives."
    }

    private func toggleSentBack() {
        withAnimation(.snappy(duration: 0.2)) {
            if purchase.returnedAt == nil {
                purchase.returnedAt = Date()
                // A fresh stamp takes the chase delay from the setting the user picked.
                purchase.refundChaseDays = RefundChaseSetting.currentDefault
                purchase.refundChaseUntil = nil
            } else {
                // Taking the item back out of the post also takes the refund stamp with it.
                purchase.returnedAt = nil
                purchase.refundedAt = nil
            }
        }
        try? modelContext.save()
        // Marks the item sent back, or takes the stamp off again, and with it the refund chase.
        NotificationManager.syncRefundChase(for: purchase)
        ReturnClockWidget.reload()
    }

    private func toggleRefundReceived() {
        guard purchase.returnedAt != nil else { return }
        withAnimation(.snappy(duration: 0.2)) {
            purchase.refundedAt = purchase.refundedAt == nil ? Date() : nil
        }
        try? modelContext.save()
        // The money arrived, or the stamp was undone: either way the chase follows the stamp.
        NotificationManager.syncRefundChase(for: purchase)
        ReturnClockWidget.reload()
    }

    private var detailsCard: some View {
        VStack(spacing: 0) {
            detailRow(
                icon: "cart",
                tint: accent,
                label: "Purchased",
                value: purchase.purchaseDate.formatted(date: .abbreviated, time: .omitted)
            )
            Divider().padding(.leading, 50)
            detailRow(
                icon: "alarm",
                tint: purchase.countdown.color,
                label: "Return deadline",
                value: purchase.deadline.formatted(date: .abbreviated, time: .omitted)
            )
            Divider().padding(.leading, 50)
            detailRow(
                icon: "creditcard",
                tint: cool,
                label: "Price",
                value: purchase.formattedPrice
            )
            Divider().padding(.leading, 50)
            detailRow(
                icon: "bell",
                tint: cool,
                label: "Reminder",
                value: ReminderLeadTime.label(for: purchase.reminderDaysBefore)
            )
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    private func detailRow(icon: String, tint: Color, label: String, value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.caption.weight(.bold))
                .foregroundStyle(tint)
                .frame(width: 26, height: 26)
                .background(tint.opacity(0.12), in: Circle())
            Text(label)
                .font(.subheadline)
            Spacer(minLength: 8)
            Text(value)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "note.text")
                    .font(.caption.weight(.bold))
                Text("Note")
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(.secondary)

            Text(purchase.note)
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .cardBackground()
    }

    // MARK: Archive

    /// A settled record can be put away, and one already put away can come back to Home.
    @ViewBuilder
    private var archiveCard: some View {
        if purchase.isArchived {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "archivebox.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(settledTint)
                    Text(archivedLine)
                        .font(.subheadline.weight(.semibold))
                    Spacer(minLength: 0)
                }

                Text("It sits in the Archive with no reminders left to fire. It stays searchable and travels in your backup.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    withAnimation(.snappy(duration: 0.25)) {
                        purchase.bringBackFromArchive()
                    }
                } label: {
                    Label("Put Back on Home", systemImage: "arrow.uturn.backward")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(settledTint)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(settledTint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Brings the record back to the list on Home")
            }
            .cardBackground()
        } else if purchase.canArchive {
            Button {
                withAnimation(.snappy(duration: 0.25)) {
                    purchase.putInArchive()
                }
            } label: {
                Label("Archive Purchase", systemImage: "archivebox")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(settledTint)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(settledTint.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Puts the record away in the Archive, off Home, without deleting it")
        }
    }

    private var archivedLine: String {
        guard let day = purchase.archivedDayText else { return "Archived" }
        return "Archived \(day)"
    }

    private var deleteButton: some View {
        Button(role: .destructive) {
            showingDeleteDialog = true
        } label: {
            Label("Delete Purchase", systemImage: "trash")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.red)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Color.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
    }

    private func cardTitle(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
    }

    // MARK: Actions

    private func delete() {
        didDelete = true
        NotificationManager.cancelReminder(for: purchase)
        NotificationManager.cancelRefundChase(for: purchase)
        NotificationManager.cancelWarrantyReminder(for: purchase)
        if let fileName = purchase.receiptFileName {
            ReceiptPhotoStore.delete(fileName)
        }
        dismiss()
        modelContext.delete(purchase)
        try? modelContext.save()
        ReturnClockWidget.reload()
    }
}

private extension View {
    func cardBackground() -> some View {
        self
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 18))
    }
}

// MARK: - The carrier and tracking number of a return

/// Keeps one optional tracking line with a return, which the user can save, change or clear.
private struct TrackingNumberEditor: View {
    @Environment(\.dismiss) private var dismiss

    private let initialValue: String
    private let onSave: (String) -> Void

    @State private var text: String

    private var trimmed: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Only a saved number can be cleared, so the button stays away when there is nothing to clear.
    private var hasSavedNumber: Bool {
        !initialValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    init(initialValue: String, onSave: @escaping (String) -> Void) {
        self.initialValue = initialValue
        self.onSave = onSave
        _text = State(initialValue: initialValue)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("UPS 1Z999AA10123456784", text: $text)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .font(.body.weight(.medium))
                } header: {
                    Text("Track with")
                } footer: {
                    Text("The carrier and the number, so the parcel can be followed from anywhere. It stays on this device with the purchase.")
                }

                if hasSavedNumber {
                    Section {
                        Button(role: .destructive) {
                            onSave("")
                            dismiss()
                        } label: {
                            Label("Clear Tracking Number", systemImage: "trash")
                        }
                    }
                }
            }
            .navigationTitle("Tracking")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        onSave(trimmed)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(trimmed.isEmpty)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

#Preview {
    NavigationStack {
        PurchaseDetailView(
            purchase: Purchase(
                name: "Running Shoes",
                store: "Nike",
                price: 129.99,
                purchaseDate: .now.addingTimeInterval(-7 * 24 * 3600),
                deadline: .now.addingTimeInterval(23 * 24 * 3600),
                status: .decide,
                note: "Size 10, ordered online with the extra laces. Order #A1293."
            )
        )
    }
    .modelContainer(for: Purchase.self, inMemory: true)
}
