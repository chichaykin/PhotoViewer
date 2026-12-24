import CoreGraphics
import Foundation
import ImageIO
import MediaEngine
import PhotoCoachCore
import UniformTypeIdentifiers
import XCTest

final class ImageDecoderAndCacheTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PhotoViewerDecoderTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
    }

    private func writeTestImage(
        named filename: String,
        width: Int,
        height: Int,
        type: UTType,
        exifOrientation: Int? = nil
    ) throws -> URL {
        let url = tempDir.appendingPathComponent(filename)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw NSError(domain: "TestError", code: 1)
        }

        context.setFillColor(red: 0.2, green: 0.5, blue: 0.8, alpha: 1.0)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(red: 0.9, green: 0.3, blue: 0.2, alpha: 1.0)
        context.fill(CGRect(x: 10, y: 10, width: width / 3, height: height / 3))

        guard let cgImage = context.makeImage(),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil) else {
            throw NSError(domain: "TestError", code: 2)
        }

        var properties: [CFString: Any] = [:]
        if let exifOrientation {
            properties[kCGImagePropertyOrientation] = exifOrientation
        }

        CGImageDestinationAddImage(destination, cgImage, properties as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return url
    }

    func testReadPixelSizeAndDecodeWithExifOrientation() throws {
        let rotatedURL = try writeTestImage(
            named: "rotated.jpg",
            width: 320,
            height: 200,
            type: .jpeg,
            exifOrientation: 6
        )

        let pixelSize = ImageDecoder.readPixelSize(url: rotatedURL)
        XCTAssertEqual(pixelSize, CGSize(width: 200, height: 320))

        let decoded = ImageDecoder.loadFullPreview(url: rotatedURL, isRaw: false)
        XCTAssertNotNil(decoded)
        XCTAssertEqual(decoded?.pixelSize, CGSize(width: 200, height: 320))
        XCTAssertEqual(decoded?.image.width, 200)
        XCTAssertEqual(decoded?.image.height, 320)

        let thumb = ImageDecoder.loadThumbnail(url: rotatedURL, maxPixelDimension: 120)
        XCTAssertNotNil(thumb)
        XCTAssertEqual(thumb?.height, 120)
    }

    func testPrefetchCacheLoadsAndCachesAssets() async throws {
        var assets: [PhotoAsset] = []
        for idx in 0..<6 {
            let url = try writeTestImage(named: "img_\(idx).png", width: 240, height: 160, type: .png)
            assets.append(
                PhotoAsset(
                    id: "asset-\(idx)",
                    displayName: "img_\(idx).png",
                    rawURL: nil,
                    jpegURL: url,
                    primaryKind: .png,
                    fileSizeBytes: 1000,
                    modificationDate: nil
                )
            )
        }

        let cache = ImagePrefetchCache(maxFullEntries: 9, maxThumbnailEntries: 50)
        let current = await cache.fullImage(for: assets[2])
        XCTAssertNotNil(current)
        XCTAssertEqual(current?.image.width, 240)

        await cache.prefetch(around: 2, in: assets, radius: 2)
        // Allow detached prefetch tasks a short window to populate cache.
        try await Task.sleep(for: .milliseconds(250))

        let neighborNext = await cache.cachedFullImage(for: assets[3].id)
        let neighborPrev = await cache.cachedFullImage(for: assets[1].id)
        XCTAssertNotNil(neighborNext)
        XCTAssertNotNil(neighborPrev)

        let thumb = await cache.thumbnail(for: assets[0])
        XCTAssertNotNil(thumb)

        await cache.clear()
        let afterClear = await cache.cachedFullImage(for: assets[2].id)
        XCTAssertNil(afterClear)
    }
}
