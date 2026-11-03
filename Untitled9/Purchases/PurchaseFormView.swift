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

    private let existing: Purchase?

    @State private var name: String = ""
    @State private var store: String = ""
    @State private var priceText: String = ""
    @State private var purchaseDate: Date = Date()
    @State private var deadline: Date = Date().addingTimeInterval(30 * 24 * 3600)
    @State private var status: PurchaseStatus = .decide
    @State private var note: String = ""
    @State private var reminderDaysBefore: Int = 3

    @State private var pickedItem: PhotosPickerItem?
    @State private var pendingImage: UIImage?
    @State private var existingImage: UIImage?
    @State private var removeExistingPhoto = false
    @State private var showFullScreenPhoto = false

    private let reminderOptions = [1, 2, 3, 7, 14]

    init(purchase: Purchase?) {
        self.existing = purchase
        _name = State(initialValue: purchase?.name ?? "")
        _store = State(initialValue: purchase?.store ?? "")
        _priceText = State(initialValue: purchase.map { String(format: "%.2f", $0.price) } ?? "")
        _purchaseDate = State(initialValue: purchase?.purchaseDate ?? Date())
        _deadline = State(initialValue: purchase?.deadline ?? Date().addingTimeInterval(30 * 24 * 3600))
        _status = State(initialValue: purchase?.status ?? .decide)
        _note = State(initialValue: purchase?.note ?? "")
        _reminderDaysBefore = State(initialValue: purchase?.reminderDaysBefore ?? 3)
        _existingImage = State(initialValue: purchase?.receiptFileName.flatMap { ReceiptPhotoStore.load($0) })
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

                Section("Dates") {
                    DatePicker("Purchased", selection: $purchaseDate, displayedComponents: .date)
                    DatePicker("Return deadline", selection: $deadline, displayedComponents: .date)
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
                            Text(days == 1 ? "1 day before" : "\(days) days before").tag(days)
                        }
                    }
                } header: {
                    Text("Reminder")
                } footer: {
                    Text("You'll get a local notification on the morning of that day. The deadline is what you enter—stores differ, so set it to your own policy.")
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
            .fullScreenCover(isPresented: $showFullScreenPhoto) {
                if let image = displayImage {
                    ReceiptPhotoViewer(image: image)
                }
            }
        }
    }

    private var receiptSection: some View {
        Section("Receipt") {
            if let image = displayImage {
                VStack(alignment: .leading, spacing: 10) {
                    Button {
                        showFullScreenPhoto = true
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

                    HStack(spacing: 12) {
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
                PhotosPicker(selection: $pickedItem, matching: .images) {
                    Label("Attach Receipt", systemImage: "camera.viewfinder")
                }
            }
        }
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
            apply(to: purchase)
            modelContext.insert(purchase)
        }
        try? modelContext.save()
        dismiss()
    }
}

// MARK: - Full-screen zoomable viewer

struct ReceiptPhotoViewer: View {
    let image: UIImage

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
        #if canImport(UIKit)
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }
            .first?.dismiss(animated: true)
        #endif
    }
}
