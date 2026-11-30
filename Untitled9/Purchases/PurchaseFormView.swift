//
//  PurchaseFormView.swift
//  ReturnClock
//

import SwiftUI
import SwiftData
import PhotosUI

struct PurchaseFormView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    /// The store windows saved in Settings, which fill in the deadline for a store the user picks.
    @Query private var windows: [ReturnWindow]

    private let existing: Purchase?

    @State private var name: String = ""
    @State private var store: String = ""
    @State private var priceText: String = ""
    @State private var purchaseDate: Date = Date()
    @State private var deadline: Date = Date().addingTimeInterval(30 * 24 * 3600)
    @State private var status: PurchaseStatus = .decide
    @State private var note: String = ""
    @State private var reminderDaysBefore: Int = 3

    /// The warranty kept beside the deadline, and whether this purchase tracks one at all.
    @State private var tracksWarranty: Bool = false
    @State private var warrantyEnd: Date = Date()

    /// True once the user set a deadline themselves, so picking a store doesn't overwrite it.
    @State private var deadlineWasEdited = false
    /// The store window whose days were last applied, so retyping the same store doesn't reapply it.
    @State private var appliedWindowKey: String?
    @State private var isApplyingWindowDeadline = false

    @State private var pickedItem: PhotosPickerItem?
    @State private var pendingImage: UIImage?
    @State private var existingImage: UIImage?
    @State private var removeExistingPhoto = false

    /// The two full-screen presentations this form has: the zoomable receipt and the scanner.
    private enum FullScreen: String, Identifiable {
        case receiptPhoto
        case scanner

        var id: String { rawValue }
    }

    @State private var fullScreen: FullScreen?

    /// What the last scan managed to read, shown under the receipt so the user knows what came back.
    @State private var scanNote: String?
    @State private var scanFoundSomething = false

    /// The lead times offered here, plus whatever this purchase already carries so an imported value stays selectable.
    private var reminderOptions: [Int] {
        var options = ReminderLeadTime.options
        if !options.contains(reminderDaysBefore) {
            options.append(reminderDaysBefore)
            options.sort()
        }
        return options
    }

    init(purchase: Purchase?) {
        self.existing = purchase
        _name = State(initialValue: purchase?.name ?? "")
        _store = State(initialValue: purchase?.store ?? "")
        _priceText = State(initialValue: purchase.map { String(format: "%.2f", $0.price) } ?? "")
        _purchaseDate = State(initialValue: purchase?.purchaseDate ?? Date())
        _deadline = State(initialValue: purchase?.deadline ?? Date().addingTimeInterval(30 * 24 * 3600))
        _status = State(initialValue: purchase?.status ?? .decide)
        _note = State(initialValue: purchase?.note ?? "")
        _reminderDaysBefore = State(initialValue: purchase?.reminderDaysBefore ?? ReminderLeadTime.currentDefault)
        _tracksWarranty = State(initialValue: purchase?.warrantyEnd != nil)
        _warrantyEnd = State(initialValue: purchase?.warrantyEnd ?? Self.oneYearAfter(purchase?.purchaseDate ?? Date()))
        _existingImage = State(initialValue: purchase?.receiptFileName.flatMap { ReceiptPhotoStore.load($0) })
        // An existing purchase keeps the deadline it was saved with until the user picks a new store.
        _deadlineWasEdited = State(initialValue: purchase != nil)
    }

    private var displayImage: UIImage? {
        if removeExistingPhoto { return pendingImage }
        return pendingImage ?? existingImage
    }

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
            && !store.trimmingCharacters(in: .whitespaces).isEmpty
            && Double(priceText.replacingOccurrences(of: ",", with: ".")) != nil
    }

    /// The saved window for the store typed above, if that store has one.
    private var matchingWindow: ReturnWindow? {
        ReturnWindow.matching(store: store, in: windows)
    }

    /// The morning the reminder lands on, for the dates currently in the form.
    private var reminderPreviewDate: Date? {
        Calendar.current.date(byAdding: .day, value: -reminderDaysBefore, to: deadline)
    }

    private var reminderFooter: String {
        switch status {
        case .keep:
            return "A purchase you're keeping doesn't get a reminder. Set the status to Decide to be reminded about it again."
        case .returning:
            return "A purchase that's already going back doesn't get a reminder. Change the status to Decide to be reminded."
        case .decide, .warranty:
            break
        }
        guard let day = reminderPreviewDate else {
            return "You'll get a local notification on the morning of the day you chose. The deadline is what you enter—stores differ, so set it to your own policy."
        }
        let date = day.formatted(date: .abbreviated, time: .omitted)
        return "You'll get a local notification at 9:00 on \(date). Change the deadline and this reminder is rescheduled."
    }

    /// What the footer says about the second alert a tracked warranty adds, or what turning it on will do.
    private var warrantyFooter: String {
        guard let preview = Calendar.current.date(byAdding: .day, value: -reminderDaysBefore, to: warrantyEnd) else {
            return "A second reminder lands on the morning before the cover runs out."
        }
        let day = preview.formatted(date: .abbreviated, time: .omitted)
        return "A second reminder lands at 9:00 on \(day), \(ReminderLeadTime.label(for: reminderDaysBefore)) the warranty ends. Change the date or the lead time and it is rescheduled."
    }

    var body: some View {
        NavigationStack {
            Form {
                receiptSection

                Section("Item") {
                    TextField("Item name", text: $name)
                        .font(.body.weight(.medium))
                    TextField("Store", text: $store)
                    TextField("Price", text: $priceText)
                        .keyboardType(.decimalPad)
                }

                Section {
                    DatePicker("Purchased", selection: $purchaseDate, displayedComponents: .date)
                    DatePicker("Return deadline", selection: $deadline, displayedComponents: .date)
                    Toggle("Track warranty", isOn: $tracksWarranty)
                    if tracksWarranty {
                        DatePicker("Warranty ends", selection: $warrantyEnd, displayedComponents: .date)
                    }
                } header: {
                    Text("Dates")
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        if let window = matchingWindow {
                            Text("\(window.store) allows \(window.daysText). You can still change the date.")
                        }
                        if tracksWarranty {
                            Text(warrantyFooter)
                        }
                    }
                }

                Section("Status") {
                    Picker("Status", selection: $status) {
                        ForEach(PurchaseStatus.allCases) { status in
                            Label(status.label, systemImage: status.icon).tag(status)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    Picker("Remind me", selection: $reminderDaysBefore) {
                        ForEach(reminderOptions, id: \.self) { days in
                            Text(ReminderLeadTime.label(for: days)).tag(days)
                        }
                    }
                } header: {
                    Text("Reminder")
                } footer: {
                    Text(reminderFooter)
                }

                Section("Note") {
                    TextField("Size, order number, anything useful", text: $note, axis: .vertical)
                        .lineLimit(3...6)
                }
            }
            .navigationTitle(existing == nil ? "New Purchase" : "Edit Purchase")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(existing == nil ? "Add" : "Save") { save() }
                        .fontWeight(.semibold)
                        .disabled(!isValid)
                }
            }
            .onChange(of: pickedItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        pendingImage = image
                        removeExistingPhoto = false
                    }
                    pickedItem = nil
                }
            }
            .onChange(of: store) { _, _ in
                let key = matchingWindow?.normalizedName
                // A different store is a fresh default: what the user typed before no longer applies.
                if key != appliedWindowKey {
                    appliedWindowKey = key
                    deadlineWasEdited = false
                    applyWindowDeadline()
                }
            }
            .onChange(of: purchaseDate) { _, _ in
                applyWindowDeadline()
            }
            .onChange(of: deadline) { _, _ in
                if isApplyingWindowDeadline {
                    isApplyingWindowDeadline = false
                } else {
                    deadlineWasEdited = true
                }
            }
            .onChange(of: tracksWarranty) { _, isOn in
                // Turning the warranty on starts it a year after the day the item was bought.
                guard isOn else { return }
                warrantyEnd = Self.oneYearAfter(purchaseDate)
            }
            .fullScreenCover(item: $fullScreen) { screen in
                switch screen {
                case .receiptPhoto:
                    if let image = displayImage {
                        ReceiptPhotoViewer(image: image)
                    }
                case .scanner:
                    ReceiptScannerView(knownStores: windows.map(\.store)) { result in
                        applyScan(result)
                    }
                }
            }
        }
    }

    private var receiptSection: some View {
        Section {
            if let image = displayImage {
                VStack(alignment: .leading, spacing: 10) {
                    Button {
                        fullScreen = .receiptPhoto
                    } label: {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(maxWidth: .infinity)
                            .frame(height: 200)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(alignment: .bottomTrailing) {
                                Image(systemName: "arrow.up.left.and.arrow.down.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(6)
                                    .background(.black.opacity(0.45), in: Circle())
                                    .padding(8)
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("View full receipt photo")

                    HStack(spacing: 8) {
                        Button {
                            fullScreen = .scanner
                        } label: {
                            Label("Scan Again", systemImage: "doc.text.viewfinder")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        PhotosPicker(selection: $pickedItem, matching: .images) {
                            Label("Replace", systemImage: "arrow.triangle.2.circlepath")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button(role: .destructive) {
                            if pendingImage != nil {
                                pendingImage = nil
                                pickedItem = nil
                            } else {
                                removeExistingPhoto = true
                            }
                        } label: {
                            Label("Remove", systemImage: "trash")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
                .padding(.vertical, 4)
            } else {
                HStack(spacing: 10) {
                    Button {
                        fullScreen = .scanner
                    } label: {
                        Label("Scan Receipt", systemImage: "doc.text.viewfinder")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)

                    PhotosPicker(selection: $pickedItem, matching: .images) {
                        Label("Attach Receipt", systemImage: "photo")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(.vertical, 4)
            }

            if let scanNote {
                scanBanner(scanNote)
            }
        } header: {
            Text("Receipt")
        } footer: {
            Text("Scan the receipt with the camera and its store, total and date are read on this device and filled in above. Nothing is uploaded.")
        }
    }

    private func scanBanner(_ note: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: scanFoundSomething ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(
                    scanFoundSomething
                        ? Color(red: 0.25, green: 0.6, blue: 0.35)
                        : Color(red: 0.85, green: 0.55, blue: 0.15)
                )

            Text(note)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 2)
    }

    /// Fills in what the scan found and keeps everything the user typed themselves.
    private func applyScan(_ result: ReceiptScanResult) {
        let fields = result.fields

        if let store = fields.store {
            self.store = store
        }
        if let date = fields.purchaseDate {
            purchaseDate = date
        }
        if let total = fields.total {
            priceText = String(format: "%.2f", total)
        }

        pendingImage = result.image
        removeExistingPhoto = false
        pickedItem = nil

        scanFoundSomething = !fields.isEmpty
        scanNote = Self.scanSummary(for: fields)
    }

    private static func scanSummary(for fields: ReceiptScanFields) -> String {
        var found: [String] = []
        if fields.store != nil { found.append("store") }
        if fields.total != nil { found.append("total") }
        if fields.purchaseDate != nil { found.append("date") }

        switch found.count {
        case 0:
            return "Nothing readable was found on that photo, so your entries are unchanged. You can scan again or type the details in by hand."
        case 3:
            return "Read the store, total and date from this receipt. Check them and fix anything that looks wrong."
        default:
            let list = ListFormatter.localizedString(byJoining: found)
            return "Read the \(list) from this receipt. The other details weren't clear, so your own entries are kept."
        }
    }

    /// Sets the deadline to the purchase date plus the store's saved window, unless the user already
    /// chose a deadline of their own.
    private func applyWindowDeadline() {
        guard !deadlineWasEdited, let window = matchingWindow else { return }

        let suggested = ReturnWindow.deadline(from: purchaseDate, days: window.days)
        guard suggested != deadline else { return }

        isApplyingWindowDeadline = true
        deadline = suggested
    }

    private func save() {
        let price = Double(priceText.replacingOccurrences(of: ",", with: ".")) ?? 0

        Task { await NotificationManager.requestPermissionIfNeeded() }

        func apply(to purchase: Purchase) {
            purchase.name = name.trimmingCharacters(in: .whitespaces)
            purchase.store = store.trimmingCharacters(in: .whitespaces)
            purchase.price = price
            purchase.purchaseDate = purchaseDate
            purchase.deadline = deadline
            purchase.status = status
            purchase.note = note
            purchase.reminderDaysBefore = reminderDaysBefore
            purchase.warrantyEnd = tracksWarranty ? warrantyEnd : nil

            if pendingImage != nil {
                if let old = purchase.receiptFileName {
                    ReceiptPhotoStore.delete(old)
                }
                purchase.receiptFileName = pendingImage.flatMap { ReceiptPhotoStore.save($0) }
            } else if removeExistingPhoto, let old = purchase.receiptFileName {
                ReceiptPhotoStore.delete(old)
                purchase.receiptFileName = nil
            }
            NotificationManager.scheduleReminder(for: purchase)
            NotificationManager.syncRefundChase(for: purchase)
            NotificationManager.syncWarrantyReminder(for: purchase)
        }

        if let existing {
            apply(to: existing)
        } else {
            let purchase = Purchase(
                name: name.trimmingCharacters(in: .whitespaces),
                store: store.trimmingCharacters(in: .whitespaces),
                price: price,
                purchaseDate: purchaseDate,
                deadline: deadline,
                status: status,
                note: note,
                reminderDaysBefore: reminderDaysBefore
            )
            modelContext.insert(purchase)
            apply(to: purchase)
        }
        try? modelContext.save()
        ReturnClockWidget.reload()
        dismiss()
    }

    /// A year after the day the purchase was made, where a new warranty date starts.
    private static func oneYearAfter(_ date: Date) -> Date {
        Calendar.current.date(byAdding: .year, value: 1, to: date) ?? date
    }
}

// MARK: - Full-screen zoomable viewer

struct ReceiptPhotoViewer: View {
    let image: UIImage

    @Environment(\.dismiss) private var dismiss

    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var dragOffset: CGSize = .zero

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .scaleEffect(scale)
                .offset(dragOffset)
                .gesture(
                    MagnificationGesture()
                        .onChanged { value in
                            scale = min(max(lastScale * value, 1), 6)
                        }
                        .onEnded { _ in
                            lastScale = scale
                            if scale <= 1.02 {
                                withAnimation(.spring(response: 0.3)) {
                                    scale = 1
                                    lastScale = 1
                                }
                            }
                        }
                )
                .simultaneousGesture(
                    DragGesture()
                        .onChanged { value in
                            if scale > 1.02 {
                                dragOffset = value.translation
                            } else {
                                dragOffset = CGSize(width: value.translation.width, height: max(0, value.translation.height))
                            }
                        }
                        .onEnded { value in
                            if scale <= 1.02 && abs(value.translation.height) > 140 {
                                dismissView()
                            } else if scale <= 1.02 {
                                withAnimation(.spring(response: 0.3)) { dragOffset = .zero }
                            }
                        }
                )
                .onTapGesture(count: 2) {
                    withAnimation(.spring(response: 0.3)) {
                        if scale > 1 {
                            scale = 1
                            lastScale = 1
                            dragOffset = .zero
                        } else {
                            scale = 2.5
                            lastScale = 2.5
                        }
                    }
                }

            VStack {
                HStack {
                    Spacer()
                    Button {
                        dismissView()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(10)
                            .background(.white.opacity(0.15), in: Circle())
                    }
                    .padding(16)
                }
                Spacer()
            }
        }
        .accessibilityLabel("Receipt photo")
    }

    private func dismissView() {
        dismiss()
    }
}
