//
//  ReceiptPhotoStore.swift
//  ReturnClock
//

import UIKit

enum ReceiptPhotoStore {
    /// The App Group folder shared with the Home Screen widget, so photos the app saved before
    /// the widget existed are moved out of the app's sandbox on first use.
    private static var receiptsDirectory: URL {
        SharedContainer.prepare()
        return SharedContainer.receiptsDirectory
    }

    static func url(for fileName: String) -> URL {
        receiptsDirectory.appendingPathComponent(fileName)
    }

    /// Downscales and writes the image to disk, returning the generated file name.
    @discardableResult
    static func save(_ image: UIImage) -> String? {
        let maxDimension: CGFloat = 1800
        let resized = downscale(image, maxDimension: maxDimension)
        guard let data = resized.jpegData(compressionQuality: 0.85) else { return nil }

        let fileName = "receipt-\(UUID().uuidString).jpg"
        do {
            try data.write(to: url(for: fileName), options: .atomic)
            return fileName
        } catch {
            return nil
        }
    }

    /// Writes already-encoded image data (restored from a backup), returning the generated file name.
    @discardableResult
    static func saveData(_ data: Data) -> String? {
        guard UIImage(data: data) != nil else { return nil }

        let fileName = "receipt-\(UUID().uuidString).jpg"
        do {
            try data.write(to: url(for: fileName), options: .atomic)
            return fileName
        } catch {
            return nil
        }
    }

    static func load(_ fileName: String) -> UIImage? {
        UIImage(contentsOfFile: url(for: fileName).path)
    }

    static func delete(_ fileName: String) {
        try? FileManager.default.removeItem(at: url(for: fileName))
    }

    private static func downscale(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let largest = max(image.size.width, image.size.height)
        guard largest > maxDimension else { return image }
        let scale = maxDimension / largest
        let newSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}
