//
//  SearchView.swift
//  ReturnClock
//

import SwiftUI
import SwiftData

// MARK: - Filter and sort options

enum SearchFilter: Hashable {
    case all
    case status(PurchaseStatus)
    case expired

    static let options: [SearchFilter] = [.all] + PurchaseStatus.allCases.map { SearchFilter.status($0) } + [.expired]

    var title: String {
        switch self {
        case .all: return "All"
        case .status(let status): return status.label
        case .expired: return "Expired"
        }
    }

    var icon: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .status(let status): return status.icon
        case .expired: return "hourglass.bottomhalf.filled"
        }
    }

    var tint: Color {
        switch self {
        case .all: return Color(red: 0.88, green: 0.32, blue: 0.25)
        case .status(let status): return status.color
        case .expired: return Color(red: 0.55, green: 0.32, blue: 0.4)
        }
    }

    func matches(_ purchase: Purchase) -> Bool {
        switch self {
        case .all: return true
        case .status(let status): return purchase.status == status
        case .expired: return purchase.countdown.isOverdue
        }
    }
}

enum SearchSort: String, CaseIterable, Identifiable {
    case deadline
    case purchaseDate
    case store

    var id: String { rawValue }

    var label: String {
        switch self {
        case .deadline: return "Deadline"
        case .purchaseDate: return "Purchase date"
        case .store: return "Store"
        }
    }

    var icon: String {
        switch self {
        case .deadline: return "clock"
        case .purchaseDate: return "calendar"
        case .store: return "bag"
        }
    }
}

// MARK: - Search screen

struct SearchView: View {
    @Query private var purchases: [Purchase]

    @State private var query: String = ""
    @State private var filter: SearchFilter = .all
    @State private var sort: SearchSort = .deadline
    @State private var selectedPurchase: Purchase?

    private let accent = Color(red: 0.88, green: 0.32, blue: 0.25)

    private var tokens: [String] {
        query.split(whereSeparator: { $0.isWhitespace }).map(String.init)
    }

    private var results: [Purchase] {
        purchases
            .filter { filter.matches($0) && matchesQuery($0) }
            .sorted(by: isOrderedBefore)
    }

    private var isFiltering: Bool {
        filter != .all || !tokens.isEmpty
    }

    private var resultCountText: String {
        switch results.count {
        case 0: return "No results"
        case 1: return "1 result"
        default: return "\(results.count) results"
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if purchases.isEmpty {
                    emptyLibrary
                } else {
                    resultsList
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Search")
            .searchable(
                text: $query,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Item, store, or note"
            )
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    sortMenu
                }
            }
            .navigationDestination(item: $selectedPurchase) { purchase in
                PurchaseDetailView(purchase: purchase)
            }
        }
    }

    // MARK: Layout

    private var resultsList: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                filterChips
                countRow
            }
            .padding(.horizontal)
            .padding(.bottom, 10)

            ScrollView {
                LazyVStack(spacing: 14) {
                    if results.isEmpty {
                        noMatches
                    } else {
                        ForEach(results) { purchase in
                            resultRow(for: purchase)
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(SearchFilter.options, id: \.self) { option in
                    chip(for: option)
                }
            }
            .padding(.vertical, 2)
            .padding(.horizontal, 1)
        }
        .scrollClipDisabled()
    }

    private func chip(for option: SearchFilter) -> some View {
        let isSelected = filter == option
        return Button {
            withAnimation(.snappy(duration: 0.22)) {
                filter = option
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: option.icon)
                    .font(.caption2.weight(.bold))
                Text(option.title)
                    .font(.caption.weight(.semibold))
            }
            .foregroundStyle(isSelected ? Color.white : option.tint)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(isSelected ? option.tint : option.tint.opacity(0.12), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(option.title) filter")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private var countRow: some View {
        HStack(spacing: 8) {
            Text(resultCountText)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .contentTransition(.numericText())
                .animation(.snappy(duration: 0.2), value: results.count)
            Spacer()
            if isFiltering {
                Button {
                    withAnimation(.snappy(duration: 0.2)) {
                        query = ""
                        filter = .all
                    }
                } label: {
                    Text("Clear")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(accent)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search and filters")
            }
        }
    }

    private func resultRow(for purchase: Purchase) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            PurchaseCardView(purchase: purchase)

            if showsNote(for: purchase) {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "note.text")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.top, 1)
                    Text(highlightedNote(purchase))
                        .font(.caption)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                .padding(.horizontal, 6)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { selectedPurchase = purchase }
        .accessibilityElement(children: .contain)
    }

    private var emptyLibrary: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(accent.opacity(0.1))
                    .frame(width: 92, height: 92)
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 36, weight: .medium))
                    .foregroundStyle(accent)
            }
            Text("Nothing to search yet")
                .font(.title3.weight(.semibold))
            Text("Purchases you add show up here, and every note you write is searchable.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var noMatches: some View {
        VStack(spacing: 8) {
            Image(systemName: "text.magnifyingglass")
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(.tertiary)
                .padding(.bottom, 2)
            Text(noMatchesTitle)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
            Text("Try another word, or pick a different filter.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if isFiltering {
                Button {
                    withAnimation(.snappy(duration: 0.2)) {
                        query = ""
                        filter = .all
                    }
                } label: {
                    Text("Clear search")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(accent)
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 48)
        .padding(.horizontal, 24)
    }

    private var noMatchesTitle: String {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "No purchases match this filter." : "No matches for “\(trimmed)”."
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sort by", selection: $sort) {
                ForEach(SearchSort.allCases) { option in
                    Label(option.label, systemImage: option.icon).tag(option)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.caption.weight(.bold))
                Text(sort.label)
                    .font(.subheadline.weight(.medium))
            }
        }
        .accessibilityLabel("Sort results, currently by \(sort.label)")
    }

    // MARK: Matching and ordering

    private func matchesQuery(_ purchase: Purchase) -> Bool {
        guard !tokens.isEmpty else { return true }
        let haystack = [purchase.name, purchase.store, purchase.note].joined(separator: " ")
        return matches(tokens, in: haystack)
    }

    private func matches(_ tokens: [String], in text: String) -> Bool {
        tokens.allSatisfy { text.localizedStandardContains($0) }
    }

    private func showsNote(for purchase: Purchase) -> Bool {
        let note = purchase.note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !note.isEmpty, !tokens.isEmpty else { return false }
        return matches(tokens, in: note)
    }

    /// Highlights the words from the query inside the note, so it is clear why a result matched.
    private func highlightedNote(_ purchase: Purchase) -> AttributedString {
        var note = AttributedString(purchase.note)
        note.foregroundColor = .secondary

        for token in tokens where !token.isEmpty {
            var searchStart = note.startIndex
            while searchStart < note.endIndex,
                  let range = note[searchStart...].range(of: token, options: [.caseInsensitive, .diacriticInsensitive]) {
                note[range].foregroundColor = accent
                searchStart = range.upperBound
            }
        }
        return note
    }

    private func isOrderedBefore(_ lhs: Purchase, _ rhs: Purchase) -> Bool {
        let byName = lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        switch sort {
        case .deadline:
            if lhs.deadline == rhs.deadline { return byName }
            return lhs.deadline < rhs.deadline
        case .purchaseDate:
            if lhs.purchaseDate == rhs.purchaseDate { return byName }
            return lhs.purchaseDate > rhs.purchaseDate
        case .store:
            switch lhs.store.localizedStandardCompare(rhs.store) {
            case .orderedAscending: return true
            case .orderedDescending: return false
            case .orderedSame: return byName
            }
        }
    }
}

#Preview {
    SearchView()
        .modelContainer(for: Purchase.self, inMemory: true)
}
