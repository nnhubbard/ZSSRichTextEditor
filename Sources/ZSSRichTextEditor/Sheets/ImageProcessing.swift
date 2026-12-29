import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Image data ready to embed or upload.
public struct PreparedImage: Sendable, Equatable {
    public var data: Data
    /// `.jpeg`, or `.png` for images with transparency.
    public var contentType: UTType

    /// A `data:` URI for embedding the image directly in the HTML.
    public var dataURI: String {
        "data:\(contentType.preferredMIMEType ?? "image/jpeg");base64,\(data.base64EncodedString())"
    }
}

enum ImageProcessing {
    /// Decodes any ImageIO-supported image (HEIC, PNG, JPEG…), applies its orientation and shrinks it
    /// to fit `maxPixelSize`. Re-encodes as JPEG, or as PNG when the image has an alpha channel so
    /// transparency isn't flattened to black. Runs off the main actor.
    @concurrent
    nonisolated static func prepare(_ data: Data, maxPixelSize: Int = 2048, quality: Double = 0.8) async -> PreparedImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }

        let hasAlpha = switch image.alphaInfo {
        case .first, .last, .premultipliedFirst, .premultipliedLast, .alphaOnly: true
        default: false
        }
        let type: UTType = hasAlpha ? .png : .jpeg

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, type.identifier as CFString, 1, nil) else {
            return nil
        }
        let properties: [CFString: Any] = hasAlpha ? [:] : [kCGImageDestinationLossyCompressionQuality: quality]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return PreparedImage(data: output as Data, contentType: type)
    }

    enum Failure: Error {
        case unreadable
    }

    /// Prepares a picked photo, uploads it if there's an uploader, and inserts it at the caret.
    ///
    /// Checks for cancellation before inserting: neither image processing nor a host's uploader is
    /// guaranteed to stop when cancelled, and an image the user cancelled must not appear anyway.
    /// - Returns: Whether the image was inserted.
    static func insertPhoto(
        _ data: Data,
        alt: String,
        into controller: RichTextEditorController,
        uploader: RichTextImageUploader?
    ) async throws -> Bool {
        guard let image = await prepare(data) else { throw Failure.unreadable }
        try Task.checkCancellation()
        let source = if let uploader {
            try await uploader(image).absoluteString
        } else {
            image.dataURI
        }
        guard !Task.isCancelled else { return false }
        controller.setImage(source: source, alt: alt)
        return true
    }
}
