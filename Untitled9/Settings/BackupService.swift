//
//  BackupService.swift
//  ReturnClock
//

import Foundation
import SwiftData

// MARK: - Backup file format

struct PurchaseBackupFile: Codable {
    static let formatIdentifier = "returnclock.backup"
    static let currentVersion = 1

    var format: String
    var version: Int
    var exportedAt: Date
    var purchases: [BackupPurchase]

    init(exportedAt: Date = Date(), purchases: [BackupPurchase]) {
        self.format = Self.formatIdentifier
        self.version = Self.currentVersion
        self.exportedAt = exportedAt
        self.purchases = purchases
    }
}

struct BackupPurchase: Codable {
    var name: String
    var store: String
    var price: Double
    var purchaseDate: Date
    var deadline: Date
    var status: String
    var note: String
    var reminderDaysBefore: Int
    /// Receipt photo location relative to the shared receipt folder ("Receipts/receipt-….jpg").
    var receiptPath: String?
    /// The receipt image itself, base64 encoded, so a backup stays one self-contained file.
    var receiptData: String?
    /// The day the item was sent back, when the user recorded it.
    var returnedAt: Date?
    /// The day the refund arrived, which settles the return.
    var refundedAt: Date?
    /// The carrier and tracking number kept with a sent-back return, absent from older backups.
    var trackingNumber: String?
    /// The day the record was put away in the Archive, absent from older backups.
    var archivedAt: Date?
    /// The day the warranty runs out, absent from older backups and from purchases without one.
    var warrantyEnd: Date?
}

enum BackupImportMode {
    case merge
    case replace
}

struct BackupImportResult {
    var imported: Int
    var skipped: Int
}

enum BackupError: LocalizedError {
    case nothingToExport
    case notABackup
    case unreadableFile

    var errorDescription: String? {
        switch self {
        case .nothingToExport:
            return "There are no purchases to back up yet."
        case .notABackup:
            return "That file is not a ReturnClock backup."
        case .unreadableFile:
            return "The file could not be opened. Try saving it to Files and importing it again."
        }
    }
}

// MARK: - Service

enum BackupService {
    static let receiptsFolderName = "Receipts"

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    // MARK: Export

    /// Serializes every purchase, with its receipt photo embedded, into a single JSON file in the temporary directory.
    static func makeBackupFile(from purchases: [Purchase]) throws -> URL {
        let sorted = purchases.sorted { $0.purchaseDate < $1.purchaseDate }
        guard !sorted.isEmpty else { throw BackupError.nothingToExport }

        let backup = PurchaseBackupFile(purchases: sorted.map(record(for:)))
        let data = try encoder.encode(backup)

        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName(for: Date()))
        try data.write(to: url, options: .atomic)
        return url
    }

    static func fileName(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return "ReturnClock Backup \(formatter.string(from: date)).json"
    }

    private static func record(for purchase: Purchase) -> BackupPurchase {
        var path: String?
        var base64: String?

        if let fileName = purchase.receiptFileName {
            path = "\(receiptsFolderName)/\(fileName)"
            if let data = try? Data(contentsOf: ReceiptPhotoStore.url(for: fileName)) {
                base64 = data.base64EncodedString()
            }
        }

        return BackupPurchase(
            name: purchase.name,
            store: purchase.store,
            price: purchase.price,
            purchaseDate: purchase.purchaseDate,
            deadline: purchase.deadline,
            status: purchase.statusRawValue,
            note: purchase.note,
            reminderDaysBefore: purchase.reminderDaysBefore,
            receiptPath: path,
            receiptData: base64,
            returnedAt: purchase.returnedAt,
            refundedAt: purchase.refundedAt,
            trackingNumber: purchase.trackingLabel,
            archivedAt: purchase.archivedAt,
            warrantyEnd: purchase.warrantyEnd
        )
    }

    // MARK: Import

    static func readBackup(from url: URL) throws -> PurchaseBackupFile {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }

        guard let data = try? Data(contentsOf: url) else { throw BackupError.unreadableFile }
        guard let backup = try? decoder.decode(PurchaseBackupFile.self, from: data) else {
            throw BackupError.notABackup
        }
        guard backup.format == PurchaseBackupFile.formatIdentifier else { throw BackupError.notABackup }
        return backup
    }

    /// Writes the backup's purchases into SwiftData, either skipping the ones already here or replacing everything.
    @MainActor
    static func apply(_ backup: PurchaseBackupFile, mode: BackupImportMode, in context: ModelContext) throws -> BackupImportResult {
        let existing = (try? context.fetch(FetchDescriptor<Purchase>())) ?? []
        var result = BackupImportResult(imported: 0, skipped: 0)

        if mode == .replace {
            for purchase in existing {
                removeFilesAndReminder(for: purchase)
                context.delete(purchase)
            }
        }

        var knownKeys = Set<String>()
        if mode == .merge {
            knownKeys = Set(existing.map { duplicateKey(name: $0.name, store: $0.store, purchaseDate: $0.purchaseDate) })
        }

        for record in backup.purchases {
            let key = duplicateKey(name: record.name, store: record.store, purchaseDate: record.purchaseDate)
            if mode == .merge && knownKeys.contains(key) {
                result.skipped += 1
                continue
            }
            knownKeys.insert(key)

            let purchase = makePurchase(from: record)
            context.insert(purchase)
            NotificationManager.scheduleReminder(for: purchase)
            NotificationManager.syncRefundChase(for: purchase)
            NotificationManager.syncWarrantyReminder(for: purchase)
            result.imported += 1
        }

        try context.save()
        ReturnClockWidget.reload()
        return result
    }

    private static func makePurchase(from record: BackupPurchase) -> Purchase {
        let purchase = Purchase(
            name: record.name,
            store: record.store,
            price: record.price,
            purchaseDate: record.purchaseDate,
            deadline: record.deadline,
            status: PurchaseStatus(rawValue: record.status) ?? .decide,
            note: record.note,
            reminderDaysBefore: record.reminderDaysBefore
        )

        // The return's two dates and its tracking number come along with the record, so a restored
        // return keeps its progress.
        purchase.returnedAt = record.returnedAt
        purchase.refundedAt = record.refundedAt
        purchase.trackingNumber = record.trackingNumber ?? ""
        // A record that was put away comes back put away, so a restore leaves Home as it was.
        purchase.archivedAt = record.archivedAt
        // A warranty saved with the record comes back with it, so its reminder is scheduled again.
        purchase.warrantyEnd = record.warrantyEnd

        if let base64 = record.receiptData,
           let data = Data(base64Encoded: base64) {
            purchase.receiptFileName = ReceiptPhotoStore.saveData(data)
        }

        return purchase
    }

    private static func removeFilesAndReminder(for purchase: Purchase) {
        NotificationManager.cancelReminder(for: purchase)
        NotificationManager.cancelRefundChase(for: purchase)
        NotificationManager.cancelWarrantyReminder(for: purchase)
        if let fileName = purchase.receiptFileName {
            ReceiptPhotoStore.delete(fileName)
        }
    }

    /// Two records are the same purchase when the item, the store and the purchase day match.
    private static func duplicateKey(name: String, store: String, purchaseDate: Date) -> String {
        let day = Int(Calendar.current.startOfDay(for: purchaseDate).timeIntervalSince1970)
        let item = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let shop = store.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "\(item)|\(shop)|\(day)"
    }
}
