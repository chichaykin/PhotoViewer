import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import PhotoCoachCore
import UniformTypeIdentifiers

public enum ImageEditExportError: LocalizedError, Sendable {
    case failedToDecodeSource
    case failedToRender
    case failedToCreateDestination
    case failedToFinalize
    case unsupportedOverwriteFormat

    public var errorDescription: String? {
        switch self {
        case .failedToDecodeSource:
            return "Не удалось загрузить исходное изображение для экспорта."
        case .failedToRender:
            return "Не удалось применить изменения геометрии."
        case .failedToCreateDestination:
            return "Не удалось создать файл для экспорта."
        case .failedToFinalize:
            return "Не удалось сохранить экспортированный JPEG."
        case .unsupportedOverwriteFormat:
            return "Нельзя перезаписать файл этого формата (например, RAW). Сохраните копию."
        }
    }
}

public enum ImageEditRenderer {
    private static let sharedContext = CIContext(options: [.useSoftwareRenderer: false])

    /// Renders `cgImage` with non-destructive geometry edits matching SwiftUI's live preview orientation.
    public static func render(cgImage: CGImage, params: PhotoEditParams) -> CGImage? {
        if params.isIdentity {
            return cgImage
        }

        let w0 = Double(cgImage.width)
        let h0 = Double(cgImage.height)
        guard w0 > 0, h0 > 0 else { return nil }

        let oriented = EditGeometryMath.orientedDimensions(
            width: w0,
            height: h0,
            quarterTurnsClockwise: params.quarterTurnsClockwise
        )
        let oW = oriented.width
        let oH = oriented.height
        guard oW > 0, oH > 0 else { return nil }

        let orientedRect = CGRect(x: 0, y: 0, width: oW, height: oH)

        var image = CIImage(cgImage: cgImage)

        // 1. Apply 90° clockwise rotations & flips in oriented space.
        // CoreImage is Y-up (positive angle = CCW), so negate clockwise angles.
        var orientTransform = CGAffineTransform(translationX: -w0 / 2.0, y: -h0 / 2.0)
        if params.quarterTurnsClockwise != 0 {
            let angle = -Double(params.quarterTurnsClockwise) * (.pi / 2.0)
            orientTransform = orientTransform.concatenating(CGAffineTransform(rotationAngle: angle))
        }
        if params.flipHorizontal || params.flipVertical {
            let sx: CGFloat = params.flipHorizontal ? -1.0 : 1.0
            let sy: CGFloat = params.flipVertical ? -1.0 : 1.0
            orientTransform = orientTransform.concatenating(CGAffineTransform(scaleX: sx, y: sy))
        }
        orientTransform = orientTransform.concatenating(CGAffineTransform(translationX: oW / 2.0, y: oH / 2.0))
        image = image.transformed(by: orientTransform).cropped(to: orientedRect)

        // 2. Apply horizon straighten with inscribed auto-fill scale (eliminates black corners).
        if params.hasStraighten {
            let fillScale = EditGeometryMath.inscribeFillScale(
                width: oW,
                height: oH,
                angleDegrees: params.straightenDegrees
            )
            let radians = -params.straightenDegrees * (.pi / 180.0)
            let straightenTransform = CGAffineTransform(translationX: -oW / 2.0, y: -oH / 2.0)
                .concatenating(CGAffineTransform(rotationAngle: radians))
                .concatenating(CGAffineTransform(scaleX: fillScale, y: fillScale))
                .concatenating(CGAffineTransform(translationX: oW / 2.0, y: oH / 2.0))

            image = image
                .clampedToExtent()
                .transformed(by: straightenTransform)
                .cropped(to: orientedRect)
        }

        // 3. Apply normalized top-left-origin crop rectangle (convert Y to CoreImage bottom-left).
        let finalRect: CGRect
        if params.hasCrop {
            let cropX = min(oW - 1.0, max(0.0, (params.cropRect.x * oW).rounded(.toNearestOrAwayFromZero)))
            let cropYFromTop = min(oH - 1.0, max(0.0, (params.cropRect.y * oH).rounded(.toNearestOrAwayFromZero)))
            let rawW = max(1.0, (params.cropRect.width * oW).rounded(.toNearestOrAwayFromZero))
            let rawH = max(1.0, (params.cropRect.height * oH).rounded(.toNearestOrAwayFromZero))
            let cropW = min(rawW, oW - cropX)
            let cropH = min(rawH, oH - cropYFromTop)
            let ciCropY = max(0.0, oH - cropYFromTop - cropH)
            let cropRect = CGRect(x: cropX, y: ciCropY, width: max(1.0, cropW), height: max(1.0, cropH))
            image = image
                .cropped(to: cropRect)
                .transformed(by: CGAffineTransform(translationX: -cropRect.origin.x, y: -cropRect.origin.y))
            finalRect = CGRect(x: 0, y: 0, width: cropRect.width, height: cropRect.height)
        } else {
            finalRect = orientedRect
        }

        let colorSpace: CGColorSpace
        if let srcSpace = cgImage.colorSpace, srcSpace.model == .rgb {
            colorSpace = srcSpace
        } else {
            colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        }

        return sharedContext.createCGImage(image, from: finalRect, format: .RGBA8, colorSpace: colorSpace)
    }

    /// Returns a writable `UTType` for direct in-place overwrite, or `nil` for read-only/RAW formats.
    public static func writableOutputType(for url: URL) -> UTType? {
        switch url.pathExtension.lowercased() {
        case "jpg", "jpeg":
            return .jpeg
        case "png":
            return .png
        case "tif", "tiff":
            return .tiff
        case "heic", "heif":
            return .heic
        default:
            return nil
        }
    }

    /// True when the asset's display file can be safely overwritten in place without touching a RAW original.
    public static func canOverwriteOriginal(asset: PhotoAsset) -> Bool {
        !asset.displaysRawFile && writableOutputType(for: asset.displayURL) != nil
    }

    /// Exports an edited JPEG copy into `destinationDirectory` (or alongside the source photo when `nil`),
    /// preserving EXIF/TIFF/GPS metadata while resetting orientation to `1` and updating pixel dimensions.
    /// Never overwrites existing files.
    public static func exportEditedCopy(
        asset: PhotoAsset,
        params: PhotoEditParams,
        in destinationDirectory: URL? = nil,
        jpegQuality: Double = 0.92
    ) throws -> URL {
        let isRaw = asset.displaysRawFile
        guard let decoded = ImageDecoder.loadFullPreview(
            url: asset.displayURL,
            isRaw: isRaw,
            maxPixelDimension: 8192
        ) else {
            throw ImageEditExportError.failedToDecodeSource
        }

        guard let rendered = render(cgImage: decoded.image, params: params) else {
            throw ImageEditExportError.failedToRender
        }

        let fm = FileManager.default
        let destinationDir = (destinationDirectory ?? asset.displayURL.deletingLastPathComponent())
            .standardizedFileURL
        try fm.createDirectory(at: destinationDir, withIntermediateDirectories: true)

        let stem = asset.displayURL.deletingPathExtension().lastPathComponent
        let outputURL = uniqueOutputURL(in: destinationDir, baseStem: stem, ext: "jpg")

        try writeRenderedImage(
            rendered,
            metadataSourceURL: asset.metadataURL,
            to: outputURL,
            outputType: .jpeg,
            jpegQuality: jpegQuality
        )

        return outputURL
    }

    /// Atomically overwrites the asset's display file with rendered geometry edits while preserving EXIF metadata.
    /// Throws `unsupportedOverwriteFormat` for standalone RAW files and unsupported extensions.
    public static func overwriteOriginal(
        asset: PhotoAsset,
        params: PhotoEditParams,
        jpegQuality: Double = 0.92
    ) throws -> URL {
        let targetURL = asset.displayURL.standardizedFileURL
        guard canOverwriteOriginal(asset: asset),
              let outputType = writableOutputType(for: targetURL) else {
            throw ImageEditExportError.unsupportedOverwriteFormat
        }

        guard let decoded = ImageDecoder.loadFullPreview(
            url: targetURL,
            isRaw: false,
            maxPixelDimension: 16384
        ) else {
            throw ImageEditExportError.failedToDecodeSource
        }

        guard let rendered = render(cgImage: decoded.image, params: params) else {
            throw ImageEditExportError.failedToRender
        }

        let fm = FileManager.default
        let directory = targetURL.deletingLastPathComponent()
        let stem = targetURL.deletingPathExtension().lastPathComponent
        let ext = targetURL.pathExtension
        let tempURL = directory.appendingPathComponent(".\(stem).photoviewer-tmp-\(UUID().uuidString).\(ext)")
        defer { try? fm.removeItem(at: tempURL) }

        try writeRenderedImage(
            rendered,
            metadataSourceURL: asset.metadataURL,
            to: tempURL,
            outputType: outputType,
            jpegQuality: jpegQuality
        )

        _ = try fm.replaceItemAt(targetURL, withItemAt: tempURL)
        return targetURL
    }

    private static func writeRenderedImage(
        _ rendered: CGImage,
        metadataSourceURL: URL,
        to outputURL: URL,
        outputType: UTType,
        jpegQuality: Double
    ) throws {
        var properties: [CFString: Any] = [:]
        if let source = CGImageSourceCreateWithURL(metadataSourceURL as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
           let copied = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
            properties = copied
        }

        // Pixels are already rendered upright, so always reset orientation tags to 1.
        properties[kCGImagePropertyOrientation] = 1
        properties[kCGImagePropertyPixelWidth] = rendered.width
        properties[kCGImagePropertyPixelHeight] = rendered.height
        if outputType == .jpeg || outputType == .heic {
            properties[kCGImageDestinationLossyCompressionQuality] = jpegQuality
        }

        if var tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            tiff[kCGImagePropertyTIFFOrientation] = 1
            properties[kCGImagePropertyTIFFDictionary] = tiff
        }
        if var exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            exif[kCGImagePropertyExifPixelXDimension] = rendered.width
            exif[kCGImagePropertyExifPixelYDimension] = rendered.height
            properties[kCGImagePropertyExifDictionary] = exif
        }

        guard let destination = CGImageDestinationCreateWithURL(
            outputURL as CFURL,
            outputType.identifier as CFString,
            1,
            nil
        ) else {
            throw ImageEditExportError.failedToCreateDestination
        }

        CGImageDestinationAddImage(destination, rendered, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw ImageEditExportError.failedToFinalize
        }
    }

    private static func uniqueOutputURL(in directory: URL, baseStem: String, ext: String) -> URL {
        let fm = FileManager.default
        let primary = directory.appendingPathComponent("\(baseStem)_edited.\(ext)")
        if !fm.fileExists(atPath: primary.path) {
            return primary
        }
        var counter = 2
        while true {
            let candidate = directory.appendingPathComponent("\(baseStem)_edited_\(counter).\(ext)")
            if !fm.fileExists(atPath: candidate.path) {
                return candidate
            }
            counter += 1
        }
    }
}
