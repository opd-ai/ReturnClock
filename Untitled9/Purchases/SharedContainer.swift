//
//  SharedContainer.swift
//  ReturnClock
//

import Foundation

/// The App Group the app shares with its Home Screen widget.
///
/// The purchase store and the receipt photos both live in this container, so the widget reads exactly
/// the purchases the app writes. Anything the app kept in its own sandbox before the widget existed is
/// moved in on first launch, so nobody loses a receipt or a deadline.
enum SharedContainer {
    /// The App Group both targets are entitled to.
    static let appGroupIdentifier = "group.com.organizationName.ReturnClock.shared"

    /// The SwiftData store file, shared with the widget.
    static let storeFileName = "ReturnClock.store"

    /// The folder receipt photos are written to, shared with the widget.
    static let receiptsFolderName = "Receipts"

    private static let legacyStoreFileName = "default.store"

    /// The group's container, or nil when the app runs without its App Group entitlement.
    static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier)
    }

    /// Where the purchase store lives, falling back to the app's own Application Support folder
    /// when the group is unavailable.
    static var storeURL: URL {
        (containerURL ?? URL.applicationSupportDirectory).appending(path: storeFileName)
    }

    /// Where receipt photos live, creating the folder the first time it is asked for.
    static var receiptsDirectory: URL {
        let directory = (containerURL ?? URL.documentsDirectory)
            .appending(path: receiptsFolderName, directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    /// Moves anything earlier versions of the app kept inside its sandbox into the group container.
    /// Runs once, and only when there is something to move.
    static func prepare() {
        _ = prepareOnce
    }

    private static let prepareOnce: Void = {
        moveLegacyStore()
        moveLegacyReceipts()
    }()

    // MARK: - Migration

    private static func moveLegacyStore() {
        guard let container = containerURL else { return }

        let manager = FileManager.default
        let legacyFolder = URL.applicationSupportDirectory
        let destination = container.appending(path: storeFileName)

        // Only take over the old store when the shared one does not exist yet.
        guard !manager.fileExists(atPath: destination.path) else { return }

        let legacyStore = legacyFolder.appending(path: legacyStoreFileName)
        guard FileManager.default.fileExists(atPath: legacyStore.path) else { return }

        move(legacyStore, to: destination)
        move(
            legacyFolder.appending(path: legacyStoreFileName + "-shm"),
            to: destination.deletingLastPathComponent().appending(path: storeFileName + "-shm")
        )
        move(
            legacyFolder.appending(path: legacyStoreFileName + "-wal"),
            to: destination.deletingLastPathComponent().appending(path: storeFileName + "-wal")
        )
        move(
            legacyFolder.appending(path: legacyStoreFileName + "_SUPPORT", directoryHint: .isDirectory),
            to: destination.deletingLastPathComponent().appending(path: storeFileName + "_SUPPORT", directoryHint: .isDirectory)
        )
    }

    private static func moveLegacyReceipts() {
        guard let container = containerURL else { return }

        let manager = FileManager.default
        let legacyFolder = URL.documentsDirectory.appending(path: receiptsFolderName, directoryHint: .isDirectory)
        guard manager.fileExists(atPath: legacyFolder.path) else { return }

        let destination = container.appending(path: receiptsFolderName, directoryHint: .isDirectory)
        try? manager.createDirectory(at: destination, withIntermediateDirectories: true)

        let files = (try? manager.contentsOfDirectory(at: legacyFolder, includingPropertiesForKeys: nil)) ?? []
        for file in files {
            let target = destination.appending(path: file.lastPathComponent)
            guard !manager.fileExists(atPath: target.path) else { continue }
            try? manager.moveItem(at: file, to: target)
        }
    }

    private static func move(_ source: URL, to destination: URL) {
        let manager = FileManager.default
        guard manager.fileExists(atPath: source.path),
              !manager.fileExists(atPath: destination.path) else { return }

        try? manager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? manager.moveItem(at: source, to: destination)
    }
}
