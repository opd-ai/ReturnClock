//
//  ReceiptScanReader.swift
//  ReturnClock
//

import Foundation
import UIKit
import Vision

/// What a scan managed to read from a receipt photo. Any field can be missing.
struct ReceiptScanFields {
    var store: String?
    var total: Double?
    var purchaseDate: Date?

    var isEmpty: Bool { store == nil && total == nil && purchaseDate == nil }
}

/// The photo the user captured together with whatever was read on it.
struct ReceiptScanResult {
    let image: UIImage
    let fields: ReceiptScanFields
}

/// Reads a receipt photo with Vision, entirely on this device, and pulls the store, the total and the
/// purchase date out of the recognised lines.
enum ReceiptReader {
    /// Recognises the text on the photo and parses the fields out of it, off the main thread.
    static func fields(in image: UIImage, knownStores: [String]) async -> ReceiptScanFields {
        await Task.detached(priority: .userInitiated) {
            let lines = recognizeLines(in: image)
            return ReceiptFieldParser.parse(lines: lines, knownStores: knownStores)
        }.value
    }

    private static func recognizeLines(in image: UIImage) -> [String] {
        guard let cgImage = uprightImage(image).cgImage else { return [] }

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true

        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return []
        }

        let observations = request.results ?? []
        // Vision counts up from the bottom of the picture, so the topmost line comes first.
        return observations
            .sorted { $0.boundingBox.origin.y > $1.boundingBox.origin.y }
            .compactMap { $0.topCandidates(1).first?.string }
    }

    /// Draws the photo upright at a size Vision handles quickly, whatever orientation it was taken in.
    private static func uprightImage(_ image: UIImage) -> UIImage {
        let maxDimension: CGFloat = 2400
        let largest = max(image.size.width, image.size.height)
        guard largest > 0 else { return image }
        if image.imageOrientation == .up, largest <= maxDimension { return image }

        let scale = largest > maxDimension ? maxDimension / largest : 1
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}

// MARK: - Turning recognised lines into fields

enum ReceiptFieldParser {
    static func parse(lines: [String], knownStores: [String]) -> ReceiptScanFields {
        let cleaned = lines
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard !cleaned.isEmpty else { return ReceiptScanFields() }

        return ReceiptScanFields(
            store: storeName(in: cleaned, knownStores: knownStores),
            total: total(in: cleaned),
            purchaseDate: purchaseDate(in: cleaned)
        )
    }

    // MARK: Store

    private static func storeName(in lines: [String], knownStores: [String]) -> String? {
        let joined = lines.joined(separator: "\n").lowercased()

        // A store the user already saved a return window for is the surest match there is.
        for store in knownStores {
            let saved = store.trimmingCharacters(in: .whitespacesAndNewlines)
            guard saved.count >= 3 else { continue }
            let pattern = "\\b" + NSRegularExpression.escapedPattern(for: saved.lowercased()) + "\\b"
            if joined.range(of: pattern, options: .regularExpression) != nil {
                return saved
            }
        }

        for line in lines.prefix(6) {
            let candidate = tidy(line)
            guard candidate.count >= 3, candidate.count <= 40 else { continue }

            let lower = candidate.lowercased()
            if skippedStoreLines.contains(where: { lower.contains($0) }) { continue }
            // Street numbers, postal codes and phone numbers.
            if lower.range(of: "\\d{3,}", options: .regularExpression) != nil { continue }
            if lower.range(of: "\\d{1,2}[:/.]\\d{1,2}", options: .regularExpression) != nil { continue }
            if !amounts(in: candidate).isEmpty { continue }
            if streetWords.contains(where: { lower.contains($0) }) { continue }

            let letters = candidate.filter { $0.isLetter }.count
            guard letters >= 3, Double(letters) >= Double(candidate.count) * 0.5 else { continue }

            return candidate
        }

        return nil
    }

    private static let skippedStoreLines = [
        "receipt", "invoice", "welcome", "thank you", "thanks", "customer copy", "cashier",
        "terminal", "order #", "order no", "order:", "duplicate", "survey", "www", "http", "@"
    ]

    private static let streetWords = [
        " street", " ave", " avenue", " road", " rd.", " blvd", " boulevard",
        " drive", " lane", " highway", " suite", " st."
    ]

    private static func tidy(_ line: String) -> String {
        let collapsed = line.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return collapsed
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "*-—:.,|_#= "))
    }

    // MARK: Total

    private static func total(in lines: [String]) -> Double? {
        let keywords = ["grand total", "total due", "amount due", "balance due", "total"]
        let excluded = ["subtotal", "saving", "%"]

        for keyword in keywords {
            for (index, line) in lines.enumerated() {
                let lower = line.lowercased()
                guard lower.contains(keyword) else { continue }
                guard !excluded.contains(where: { lower.contains($0) }) else { continue }

                if let amount = amounts(in: line).last { return amount }
                // Some receipts print the word and the amount on separate lines.
                if index + 1 < lines.count, let amount = amounts(in: lines[index + 1]).last {
                    return amount
                }
            }
        }

        return largestPlausibleAmount(in: lines)
    }

    /// With no total label to go on, the largest figure on the receipt is the best guess.
    private static func largestPlausibleAmount(in lines: [String]) -> Double? {
        let excluded = ["subtotal", "tax", "change", "cash", "tender", "saving", "%", "balance forward", "points"]

        var best: Double?
        for line in lines {
            let lower = line.lowercased()
            guard !excluded.contains(where: { lower.contains($0) }) else { continue }
            for amount in amounts(in: line) where amount > 0 && amount < 100_000 {
                if let current = best {
                    if amount > current { best = amount }
                } else {
                    best = amount
                }
            }
        }
        return best
    }

    // MARK: Date

    private static func purchaseDate(in lines: [String]) -> Date? {
        guard let detector = dateDetector else { return nil }

        let calendar = Calendar.current
        let now = Date()
        let latest = calendar.date(byAdding: .day, value: 1, to: now) ?? now
        let earliest = calendar.date(byAdding: .year, value: -6, to: now) ?? .distantPast

        for line in lines {
            guard let date = firstDate(in: line, detector: detector) else { continue }
            guard date >= earliest, date <= latest else { continue }
            return calendar.startOfDay(for: date)
        }
        return nil
    }

    private static func firstDate(in line: String, detector: NSDataDetector) -> Date? {
        let range = NSRange(line.startIndex..., in: line)
        for match in detector.matches(in: line, options: [], range: range) {
            guard let date = match.date, let textRange = Range(match.range, in: line) else { continue }
            // A bare clock time ("10:24 AM") is not a purchase date.
            if looksLikeADate(String(line[textRange])) { return date }
        }
        return nil
    }

    private static func looksLikeADate(_ text: String) -> Bool {
        if text.range(of: "\\d{4}", options: .regularExpression) != nil { return true }
        if text.range(of: "\\d{1,2}[/.-]\\d{1,2}[/.-]\\d{2}", options: .regularExpression) != nil {
            return true
        }
        let lower = text.lowercased()
        let hasMonthName = monthNames.contains { lower.contains($0) }
        return hasMonthName && text.contains(where: { $0.isNumber })
    }

    private static let monthNames = [
        "jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"
    ]

    private static let dateDetector: NSDataDetector? = try? NSDataDetector(
        types: NSTextCheckingResult.CheckingType.date.rawValue
    )

    // MARK: Amounts

    private static let amountPattern =
        "(?<![\\d.,])\\$?\\s?(\\d{1,3}(?:,\\d{3})+|\\d+)\\.(\\d{2})(?!\\d)"

    private static let amountRegex: NSRegularExpression? = try? NSRegularExpression(pattern: amountPattern)

    /// Every money figure on a line, in the order it appears.
    private static func amounts(in line: String) -> [Double] {
        guard let regex = amountRegex else { return [] }
        let range = NSRange(line.startIndex..., in: line)

        return regex.matches(in: line, range: range).compactMap { match in
            guard let matchRange = Range(match.range, in: line) else { return nil }
            var text = String(line[matchRange])
            text = text.replacingOccurrences(of: "$", with: "")
            text = text.replacingOccurrences(of: ",", with: "")
            text = text.trimmingCharacters(in: .whitespaces)
            return Double(text)
        }
    }
}
