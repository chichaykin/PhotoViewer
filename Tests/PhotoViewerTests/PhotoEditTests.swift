import CoreGraphics
import Foundation
import ImageIO
import MediaEngine
import PhotoCoachCore
import UniformTypeIdentifiers
import XCTest

final class PhotoEditTests: XCTestCase {
    func testInscribeFillScaleEliminatesBlackCorners() {
        XCTAssertEqual(EditGeometryMath.inscribeFillScale(width: 3000, height: 2000, angleDegrees: 0), 1.0, accuracy: 0.0001)

        // 45° rotation on a square requires exact √2 scale.
        XCTAssertEqual(
            EditGeometryMath.inscribeFillScale(width: 1000, height: 1000, angleDegrees: 45),
            sqrt(2.0),
            accuracy: 0.0001
        )

        // Positive and negative angles produce identical inscribed zoom factor.
        let pos = EditGeometryMath.inscribeFillScale(width: 3000, height: 2000, angleDegrees: 12.5)
        let neg = EditGeometryMath.inscribeFillScale(width: 3000, height: 2000, angleDegrees: -12.5)
        XCTAssertEqual(pos, neg, accuracy: 0.0001)
        XCTAssertGreaterThan(pos, 1.0)
    }

    func testImageEditRendererRotate90FlipAndCropAccuracy() throws {
        // 200x100 quadrant test image:
        // Top-Left = Red, Top-Right = Green, Bottom-Left = Blue, Bottom-Right = Yellow
        let src = try makeQuadrantImage(width: 200, height: 100)

        // 90° clockwise rotation:
        // Output should be 100x200; Top-Left becomes Blue, Top-Right becomes Red,
        // Bottom-Left becomes Yellow, Bottom-Right becomes Green.
        let rotParams = PhotoEditParams(quarterTurnsClockwise: 1)
        let rotated = try XCTUnwrap(ImageEditRenderer.render(cgImage: src, params: rotParams))
        XCTAssertEqual(rotated.width, 100)
        XCTAssertEqual(rotated.height, 200)

        assertColor(pixel(in: rotated, x: 20, y: 20), approx: (0, 0, 255))     // Blue at top-left
        assertColor(pixel(in: rotated, x: 80, y: 20), approx: (255, 0, 0))     // Red at top-right
        assertColor(pixel(in: rotated, x: 20, y: 180), approx: (255, 255, 0))  // Yellow at bottom-left
        assertColor(pixel(in: rotated, x: 80, y: 180), approx: (0, 255, 0))    // Green at bottom-right

        // Rotate 90° CW + Flip Horizontal (in oriented space):
        // Top-Left swaps with Top-Right -> Red at top-left, Blue at top-right.
        let rotFlipParams = PhotoEditParams(quarterTurnsClockwise: 1, flipHorizontal: true)
        let rotFlipped = try XCTUnwrap(ImageEditRenderer.render(cgImage: src, params: rotFlipParams))
        assertColor(pixel(in: rotFlipped, x: 20, y: 20), approx: (255, 0, 0))  // Red at top-left
        assertColor(pixel(in: rotFlipped, x: 80, y: 20), approx: (0, 0, 255))  // Blue at top-right

        // Crop top-left quadrant (top-left origin normalized rect) -> Red only.
        let cropParams = PhotoEditParams(
            cropRect: PhotoCoachCore.NormalizedRect(x: 0.0, y: 0.0, width: 0.5, height: 0.5)
        )
        let cropped = try XCTUnwrap(ImageEditRenderer.render(cgImage: src, params: cropParams))
        XCTAssertEqual(cropped.width, 100)
        XCTAssertEqual(cropped.height, 50)
        assertColor(pixel(in: cropped, x: 50, y: 25), approx: (255, 0, 0))
    }

    func testImageEditRendererStraightenProducesNoBlackCorners() throws {
        // Solid bright teal image so any black corner leak is immediately obvious.
        let src = try makeSolidImage(width: 300, height: 200, r: 40, g: 180, b: 220)
        let params = PhotoEditParams(straightenDegrees: 18.0)
        let rendered = try XCTUnwrap(ImageEditRenderer.render(cgImage: src, params: params))

        XCTAssertEqual(rendered.width, 300)
        XCTAssertEqual(rendered.height, 200)

        let corners = [
            pixel(in: rendered, x: 0, y: 0),
            pixel(in: rendered, x: 299, y: 0),
            pixel(in: rendered, x: 0, y: 199),
            pixel(in: rendered, x: 299, y: 199)
        ]
        for corner in corners {
            assertColor(corner, approx: (40, 180, 220), tolerance: 12)
        }
    }

    func testEditStorePersistsAndClearsWithoutTouchingPhotoFolder() async throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("PhotoViewerEditStoreTests-\(UUID().uuidString)", isDirectory: true)
        let photoDir = tempRoot.appendingPathComponent("Photos", isDirectory: true)
        let storeDir = tempRoot.appendingPathComponent("Edits", isDirectory: true)
        try fm.createDirectory(at: photoDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let store = EditStore(baseDirectory: storeDir)
        let params = PhotoEditParams(
            quarterTurnsClockwise: 2,
            flipHorizontal: true,
            straightenDegrees: -4.2,
            cropRect: PhotoCoachCore.NormalizedRect(x: 0.1, y: 0.1, width: 0.8, height: 0.75),
            aspectPreset: .ratio4x3
        )

        _ = try await store.setEdit(params, for: "asset-1", in: photoDir)
        let loaded = await store.loadState(for: photoDir)
        XCTAssertEqual(loaded.edit(for: "asset-1"), params)

        // Photo folder must remain completely untouched.
        let photoContents = try fm.contentsOfDirectory(atPath: photoDir.path)
        XCTAssertTrue(photoContents.isEmpty)

        // Setting identity removes the persisted edit entry.
        _ = try await store.setEdit(.identity, for: "asset-1", in: photoDir)
        let afterClear = await store.loadState(for: photoDir)
        XCTAssertNil(afterClear.edit(for: "asset-1"))
    }

    func testExportEditedCopyWritesJpegInSameFolderWithExif() throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("PhotoViewerExportEditTests-\(UUID().uuidString)", isDirectory: true)
        let nestedDir = tempRoot.appendingPathComponent("Nested", isDirectory: true)
        try fm.createDirectory(at: nestedDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let sourceURL = nestedDir.appendingPathComponent("DSC_0042.jpg")
        let srcImage = try makeQuadrantImage(width: 400, height: 300)

        let sourceProps: [CFString: Any] = [
            kCGImagePropertyOrientation: 6,
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFMake: "Sony",
                kCGImagePropertyTIFFModel: "ILCE-7M4",
                kCGImagePropertyTIFFOrientation: 6
            ],
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifISOSpeedRatings: [400],
                kCGImagePropertyExifFNumber: 2.8,
                kCGImagePropertyExifExposureTime: 0.004
            ]
        ]

        let dest = try XCTUnwrap(CGImageDestinationCreateWithURL(sourceURL as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, srcImage, sourceProps as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(dest))

        let asset = PhotoAsset(
            id: sourceURL.path,
            displayName: sourceURL.lastPathComponent,
            rawURL: nil,
            jpegURL: sourceURL,
            primaryKind: .jpeg,
            fileSizeBytes: 1024,
            modificationDate: nil
        )

        let params = PhotoEditParams(
            quarterTurnsClockwise: 1,
            straightenDegrees: 3.0,
            cropRect: PhotoCoachCore.NormalizedRect(x: 0.0, y: 0.0, width: 1.0, height: 1.0)
        )

        let exported1 = try ImageEditRenderer.exportEditedCopy(asset: asset, params: params)
        let exported2 = try ImageEditRenderer.exportEditedCopy(asset: asset, params: params)

        XCTAssertEqual(exported1.deletingLastPathComponent().standardizedFileURL, nestedDir.standardizedFileURL)
        XCTAssertEqual(exported2.deletingLastPathComponent().standardizedFileURL, nestedDir.standardizedFileURL)
        XCTAssertEqual(exported1.lastPathComponent, "DSC_0042_edited.jpg")
        XCTAssertEqual(exported2.lastPathComponent, "DSC_0042_edited_2.jpg")
        XCTAssertFalse(fm.fileExists(atPath: tempRoot.appendingPathComponent("Edited").path))
        XCTAssertFalse(fm.fileExists(atPath: nestedDir.appendingPathComponent("Edited").path))
        XCTAssertTrue(fm.fileExists(atPath: sourceURL.path))

        let entry = FileEntry(url: exported1)
        let standalone = try XCTUnwrap(PhotoPairMerger.standaloneAsset(for: entry))
        let merged = try XCTUnwrap(PhotoPairMerger.merge(entries: [entry]).first)
        XCTAssertEqual(standalone.id, merged.id)

        let exported2Asset = try XCTUnwrap(PhotoPairMerger.standaloneAsset(for: FileEntry(url: exported2)))
        var ordered = [exported2Asset, asset, standalone]
        PhotoPairMerger.sort(&ordered)
        XCTAssertEqual(ordered.map(\.id), [asset.id, standalone.id, exported2Asset.id])

        let exportedSource = try XCTUnwrap(CGImageSourceCreateWithURL(exported1 as CFURL, nil))
        let props = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(exportedSource, 0, nil) as? [CFString: Any])

        // Orientation must be reset to 1 while EXIF metadata is preserved.
        XCTAssertEqual((props[kCGImagePropertyOrientation] as? NSNumber)?.intValue, 1)
        let tiff = try XCTUnwrap(props[kCGImagePropertyTIFFDictionary] as? [CFString: Any])
        XCTAssertEqual((tiff[kCGImagePropertyTIFFOrientation] as? NSNumber)?.intValue, 1)
        XCTAssertEqual(tiff[kCGImagePropertyTIFFModel] as? String, "ILCE-7M4")

        let exif = try XCTUnwrap(props[kCGImagePropertyExifDictionary] as? [CFString: Any])
        XCTAssertEqual((exif[kCGImagePropertyExifFNumber] as? NSNumber)?.doubleValue ?? 0, 2.8, accuracy: 0.01)
    }

    func testOverwriteOriginalReplacesJpegInPlaceWithExifAndNoTempFiles() throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("PhotoViewerOverwriteTests-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let sourceURL = tempRoot.appendingPathComponent("DSC_0100.jpg")
        let srcImage = try makeQuadrantImage(width: 400, height: 300)

        let sourceProps: [CFString: Any] = [
            kCGImagePropertyOrientation: 6,
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFMake: "Sony",
                kCGImagePropertyTIFFModel: "ILCE-7M4",
                kCGImagePropertyTIFFOrientation: 6
            ],
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifISOSpeedRatings: [400],
                kCGImagePropertyExifFNumber: 2.8,
                kCGImagePropertyExifExposureTime: 0.004
            ]
        ]

        let dest = try XCTUnwrap(CGImageDestinationCreateWithURL(sourceURL as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, srcImage, sourceProps as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(dest))

        let asset = PhotoAsset(
            id: sourceURL.path,
            displayName: sourceURL.lastPathComponent,
            rawURL: nil,
            jpegURL: sourceURL,
            primaryKind: .jpeg,
            fileSizeBytes: 1024,
            modificationDate: nil
        )

        XCTAssertTrue(ImageEditRenderer.canOverwriteOriginal(asset: asset))

        // Source has Orientation 6 -> decoded upright size is 300x400.
        // Rotate 90° CW -> 400x300, then crop 50% x 50% -> 200x150.
        let params = PhotoEditParams(
            quarterTurnsClockwise: 1,
            cropRect: PhotoCoachCore.NormalizedRect(x: 0.0, y: 0.0, width: 0.5, height: 0.5)
        )

        let replacedURL = try ImageEditRenderer.overwriteOriginal(asset: asset, params: params)
        XCTAssertEqual(replacedURL.standardizedFileURL, sourceURL.standardizedFileURL)

        let contents = try fm.contentsOfDirectory(atPath: tempRoot.path)
        XCTAssertEqual(contents, ["DSC_0100.jpg"])

        let replacedSource = try XCTUnwrap(CGImageSourceCreateWithURL(replacedURL as CFURL, nil))
        let props = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(replacedSource, 0, nil) as? [CFString: Any])
        XCTAssertEqual((props[kCGImagePropertyOrientation] as? NSNumber)?.intValue, 1)
        XCTAssertEqual((props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue, 200)
        XCTAssertEqual((props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue, 150)

        let tiff = try XCTUnwrap(props[kCGImagePropertyTIFFDictionary] as? [CFString: Any])
        XCTAssertEqual((tiff[kCGImagePropertyTIFFOrientation] as? NSNumber)?.intValue, 1)
        XCTAssertEqual(tiff[kCGImagePropertyTIFFModel] as? String, "ILCE-7M4")

        let exif = try XCTUnwrap(props[kCGImagePropertyExifDictionary] as? [CFString: Any])
        XCTAssertEqual((exif[kCGImagePropertyExifFNumber] as? NSNumber)?.doubleValue ?? 0, 2.8, accuracy: 0.01)
    }

    func testOverwriteOriginalRejectsStandaloneRawAsset() {
        let rawURL = URL(fileURLWithPath: "/tmp/DSC_0200.ARW")
        let asset = PhotoAsset(
            id: rawURL.path,
            displayName: rawURL.lastPathComponent,
            rawURL: rawURL,
            jpegURL: nil,
            primaryKind: .raw,
            fileSizeBytes: 1024,
            modificationDate: nil
        )

        XCTAssertFalse(ImageEditRenderer.canOverwriteOriginal(asset: asset))
        XCTAssertThrowsError(try ImageEditRenderer.overwriteOriginal(asset: asset, params: PhotoEditParams(quarterTurnsClockwise: 1))) { error in
            guard case ImageEditExportError.unsupportedOverwriteFormat = error else {
                XCTFail("Expected unsupportedOverwriteFormat, got \(error)")
                return
            }
        }
    }

    // MARK: - Helpers

    private func makeSolidImage(width: Int, height: Int, r: UInt8, g: UInt8, b: UInt8) throws -> CGImage {
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        for i in stride(from: 0, to: bytes.count, by: 4) {
            bytes[i] = r
            bytes[i + 1] = g
            bytes[i + 2] = b
            bytes[i + 3] = 255
        }
        return try makeCGImage(from: &bytes, width: width, height: height)
    }

    private func makeQuadrantImage(width: Int, height: Int) throws -> CGImage {
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let midX = width / 2
        let midY = height / 2
        for y in 0..<height {
            for x in 0..<width {
                let idx = (y * width + x) * 4
                let r: UInt8
                let g: UInt8
                let b: UInt8
                if y < midY && x < midX {
                    (r, g, b) = (255, 0, 0)       // Top-left: Red
                } else if y < midY && x >= midX {
                    (r, g, b) = (0, 255, 0)       // Top-right: Green
                } else if y >= midY && x < midX {
                    (r, g, b) = (0, 0, 255)       // Bottom-left: Blue
                } else {
                    (r, g, b) = (255, 255, 0)     // Bottom-right: Yellow
                }
                bytes[idx] = r
                bytes[idx + 1] = g
                bytes[idx + 2] = b
                bytes[idx + 3] = 255
            }
        }
        return try makeCGImage(from: &bytes, width: width, height: height)
    }

    private func makeCGImage(from bytes: inout [UInt8], width: Int, height: Int) throws -> CGImage {
        let colorSpace = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        let image: CGImage? = bytes.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(
                data: buf.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            ) else { return nil }
            return ctx.makeImage()
        }
        return try XCTUnwrap(image)
    }

    private func pixel(in image: CGImage, x: Int, y: Int) -> (UInt8, UInt8, UInt8) {
        let w = image.width
        let h = image.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        bytes.withUnsafeMutableBytes { buf in
            let ctx = CGContext(
                data: buf.baseAddress,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: w * 4,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            )!
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        let idx = (y * w + x) * 4
        return (bytes[idx], bytes[idx + 1], bytes[idx + 2])
    }

    private func assertColor(
        _ actual: (UInt8, UInt8, UInt8),
        approx expected: (UInt8, UInt8, UInt8),
        tolerance: Int = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertLessThanOrEqual(abs(Int(actual.0) - Int(expected.0)), tolerance, "Red mismatch: \(actual) vs \(expected)", file: file, line: line)
        XCTAssertLessThanOrEqual(abs(Int(actual.1) - Int(expected.1)), tolerance, "Green mismatch: \(actual) vs \(expected)", file: file, line: line)
        XCTAssertLessThanOrEqual(abs(Int(actual.2) - Int(expected.2)), tolerance, "Blue mismatch: \(actual) vs \(expected)", file: file, line: line)
    }
}
