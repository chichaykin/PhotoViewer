import CoreGraphics
import Foundation
import ImageIO

public struct DecodedImageResult: @unchecked Sendable {
    public let image: CGImage
    public let pixelSize: CGSize
    public let isEmbeddedPreview: Bool

    public init(image: CGImage, pixelSize: CGSize, isEmbeddedPreview: Bool) {
        self.image = image
        self.pixelSize = pixelSize
        self.isEmbeddedPreview = isEmbeddedPreview
    }
}

public enum ImageDecoder {
    private static let minimumAcceptableRawPreviewEdge = 1200

    public static func readPixelSize(url: URL) -> CGSize? {
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions as CFDictionary) else {
            return nil
        }
        return readPixelSize(source: source)
    }

    public static func readPixelSize(source: CGImageSource) -> CGSize? {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue,
              width > 0, height > 0 else {
            return nil
        }

        let orientation = (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        // EXIF orientations 5...8 swap width and height.
        if (5...8).contains(orientation) {
            return CGSize(width: height, height: width)
        }
        return CGSize(width: width, height: height)
    }

    public static func loadFullPreview(
        url: URL,
        isRaw: Bool,
        maxPixelDimension: Int = 4096
    ) -> DecodedImageResult? {
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions as CFDictionary) else {
            return nil
        }

        let headerPixelSize = readPixelSize(source: source)

        if isRaw {
            let embeddedOptions: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageIfAbsent: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixelDimension,
                kCGImageSourceShouldCacheImmediately: true
            ]

            if let embedded = CGImageSourceCreateThumbnailAtIndex(source, 0, embeddedOptions as CFDictionary),
               max(embedded.width, embedded.height) >= minimumAcceptableRawPreviewEdge {
                let size = headerPixelSize ?? CGSize(width: embedded.width, height: embedded.height)
                return DecodedImageResult(image: embedded, pixelSize: size, isEmbeddedPreview: true)
            }

            // Fallback when RAW contains only a tiny embedded thumbnail (e.g. 160px).
            let fallbackMax = min(maxPixelDimension, 3200)
            let fallbackOptions: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: fallbackMax,
                kCGImageSourceShouldCacheImmediately: true
            ]
            guard let decoded = CGImageSourceCreateThumbnailAtIndex(source, 0, fallbackOptions as CFDictionary) else {
                return nil
            }
            let size = headerPixelSize ?? CGSize(width: decoded.width, height: decoded.height)
            return DecodedImageResult(image: decoded, pixelSize: size, isEmbeddedPreview: false)
        }

        let effectiveMax: Int
        if let headerPixelSize {
            effectiveMax = min(maxPixelDimension, max(1, Int(max(headerPixelSize.width, headerPixelSize.height).rounded())))
        } else {
            effectiveMax = maxPixelDimension
        }

        let standardOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: effectiveMax,
            kCGImageSourceShouldCacheImmediately: true
        ]

        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, standardOptions as CFDictionary) else {
            return nil
        }

        let size = headerPixelSize ?? CGSize(width: cgImage.width, height: cgImage.height)
        return DecodedImageResult(image: cgImage, pixelSize: size, isEmbeddedPreview: false)
    }

    public static func loadThumbnail(url: URL, maxPixelDimension: Int = 240) -> CGImage? {
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions as CFDictionary) else {
            return nil
        }

        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageIfAbsent: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelDimension,
            kCGImageSourceShouldCacheImmediately: true
        ]

        return CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary)
    }
}
