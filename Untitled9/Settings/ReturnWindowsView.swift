//
//  ReturnWindowsView.swift
//  ReturnClock
//

import SwiftUI
import SwiftData

/// The stores whose return policy the user has recorded, so a purchase there can fill in its deadline.
struct ReturnWindowsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var windows: [ReturnWindow]
    @Query private var purchases: [Purchase]

    @State private var editor: EditorTarget?

    private let accent = Color(red: 0.88, green: 0.32, blue: 0.25)

    /// What the sheet is opened for: an existing window, or a store that has none yet.
    private struct EditorTarget: Identifiable {
        let id = UUID()
        let window: ReturnWindow?
        let suggestedStore: String
    }

    private var sortedWindows: [ReturnWindow] {
        windows.sorted { $0.store.localizedStandardCompare($1.store) == .orderedAscending }
    }

    /// Stores the user already bought from that have no window saved, alphabetically and one per store.
    private var storesWithoutWindow: [String] {
        let saved = Set(windows.map(\.normalizedName))
        var seen = Set<String>()
        var names: [String] = []

        for purchase in purchases {
            let name = purchase.store.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            let key = ReturnWindow.normalize(name)
            guard !saved.contains(key), !seen.contains(key) else { continue }
            seen.insert(key)
            names.append(name)
        }

        return names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    var body: some View {
        List {
            savedSection
            if !storesWithoutWindow.isEmpty {
                suggestionSection
            }
        }
        .navigationTitle("Return Windows")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    editor = EditorTarget(window: nil, suggestedStore: "")
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Add return window")
            }
        }
        .sheet(item: $editor) { target in
            ReturnWindowFormView(window: target.window, suggestedStore: target.suggestedStore)
        }
    }

    // MARK: Sections

    @ViewBuilder
    private var savedSection: some View {
        Section {
            if sortedWindows.isEmpty {
                emptyState
            } else {
                ForEach(sortedWindows) { window in
                    Button {
                        editor = EditorTarget(window: window, suggestedStore: window.store)
                    } label: {
                        windowRow(window)
                    }
                    .buttonStyle(.plain)
                }
                .onDelete(perform: delete)
            }
        } header: {
            Text("Saved Windows")
        } footer: {
            Text("Pick one of these stores when you add or edit a purchase and its deadline fills in from the days you saved here. You can still change the date afterwards.")
        }
    }

    @ViewBuilder
    private var suggestionSection: some View {
        Section {
            ForEach(storesWithoutWindow, id: \.self) { name in
                Button {
                    editor = EditorTarget(window: nil, suggestedStore: name)
                } label: {
                    suggestionRow(name)
                }
                .buttonStyle(.plain)
            }
        } header: {
            Text("Stores Without a Window")
        } footer: {
            Text("Stores from purchases you already recorded. Tap one to set how many days it allows.")
        }
    }

    // MARK: Rows

    private func windowRow(_ window: ReturnWindow) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(accent, in: RoundedRectangle(cornerRadius: 8))

            Text(window.store)
                .font(.body.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)

            Spacer(minLength: 8)

            Text(window.daysText)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(accent.opacity(0.12), in: Capsule())

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(window.store), \(window.daysText). Tap to edit.")
    }

    private func suggestionRow(_ name: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "bag")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 30, height: 30)
                .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8))

            Text(name)
                .font(.body.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)

            Spacer(minLength: 8)

            Label("Add", systemImage: "plus")
                .labelStyle(.titleAndIcon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(accent.opacity(0.12), in: Capsule())
        }
        .contentShape(Rectangle())
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Give \(name) a return window")
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(accent)
                .frame(width: 64, height: 64)
                .background(accent.opacity(0.1), in: Circle())

            Text("No return windows yet")
                .font(.headline)

            Text("Add the days each store gives you — Best Buy 15, Target 30 — and a purchase there starts with its deadline already filled in.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button {
                editor = EditorTarget(window: nil, suggestedStore: "")
            } label: {
                Label("Add a Store", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(accent, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .padding(.horizontal, 8)
        .listRowSeparator(.hidden)
    }

    // MARK: Actions

    private func delete(at offsets: IndexSet) {
        let targets = sortedWindows
        for index in offsets where targets.indices.contains(index) {
            modelContext.delete(targets[index])
        }
        try? modelContext.save()
    }
}

// MARK: - Add or edit one window

struct ReturnWindowFormView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var allWindows: [ReturnWindow]

    private let existing: ReturnWindow?

    @State private var store: String
    @State private var days: Int
    @State private var showingDeleteConfirmation = false

    private let accent = Color(red: 0.88, green: 0.32, blue: 0.25)

    init(window: ReturnWindow?, suggestedStore: String) {
        self.existing = window
        _store = State(initialValue: window?.store ?? suggestedStore)
        _days = State(initialValue: window?.days ?? 30)
    }

    private var trimmedStore: String {
        store.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isValid: Bool {
        !trimmedStore.isEmpty && days >= 1
    }

    private var daysText: String { days == 1 ? "1 day" : "\(days) days" }

    var body: some View {
        NavigationStack {
            Form {
                Section("Store") {
                    TextField("Store name", text: $store)
                        .font(.body.weight(.medium))
                        .textInputAutocapitalization(.words)
                }

                Section {
                    Stepper(value: $days, in: 1...365) {
                        HStack {
                            Text("Return window")
                            Spacer(minLength: 8)
                            Text(daysText)
                                .font(.body.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(accent)
                        }
                    }
                } header: {
                    Text("Days Allowed")
                } footer: {
                    Text("A purchase at this store starts with its deadline set to the purchase date plus this many days. Every purchase can still use a different date.")
                }

                if existing != nil {
                    Section {
                        Button(role: .destructive) {
                            showingDeleteConfirmation = true
                        } label: {
                            Label("Delete Window", systemImage: "trash")
                        }
                    }
                }
            }
            .navigationTitle(existing == nil ? "New Return Window" : "Edit Return Window")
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
            .confirmationDialog(
                "Delete this window?",
                isPresented: $showingDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button("Delete Window", role: .destructive) { delete() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Purchases you already recorded keep the deadlines they have.")
            }
        }
    }

    private func save() {
        let name = trimmedStore
        let key = ReturnWindow.normalize(name)

        if let existing {
            existing.store = name
            existing.days = days
            // One window per store: fold away a second entry for the same store, should one exist.
            if let duplicate = allWindows.first(where: { $0 !== existing && $0.normalizedName == key }) {
                modelContext.delete(duplicate)
            }
        } else if let duplicate = allWindows.first(where: { $0.normalizedName == key }) {
            duplicate.store = name
            duplicate.days = days
        } else {
            modelContext.insert(ReturnWindow(store: name, days: days))
        }

        try? modelContext.save()
        dismiss()
    }

    private func delete() {
        guard let existing else { return }
        modelContext.delete(existing)
        try? modelContext.save()
        dismiss()
    }
}

#Preview {
    NavigationStack {
        ReturnWindowsView()
    }
    .modelContainer(for: [Purchase.self, ReturnWindow.self], inMemory: true)
}
