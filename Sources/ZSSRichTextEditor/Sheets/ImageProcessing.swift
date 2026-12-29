import Foundation
import ImageIO
import UniformTypeIdentifiers

enum ImageProcessing {
    /// Decodes any ImageIO-supported image (HEIC, PNG, JPEG…), applies its orientation,
    /// shrinks it to fit `maxPixelSize`, and re-encodes it as JPEG. Runs off the main actor.
    @concurrent
    nonisolated static func downscaledJPEG(from data: Data, maxPixelSize: Int = 2048, quality: Double = 0.8) async -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }
}
