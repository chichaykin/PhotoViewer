import CoreGraphics
import Foundation
import MediaEngine
import PhotoCoachCore
import XCTest

final class HistogramCalculatorTests: XCTestCase {
    private func makeSolidImage(width: Int, height: Int, r: UInt8, g: UInt8, b: UInt8) throws -> CGImage {
        let count = width * height * 4
        var bytes = [UInt8](repeating: 255, count: count)
        var idx = 0
        while idx < count {
            bytes[idx] = r
            bytes[idx + 1] = g
            bytes[idx + 2] = b
            bytes[idx + 3] = 255
            idx += 4
        }
        return try makeImage(from: bytes, width: width, height: height)
    }

    private func makeSplitImage(width: Int, height: Int) throws -> CGImage {
        let count = width * height * 4
        var bytes = [UInt8](repeating: 255, count: count)
        let halfX = width / 2
        for y in 0..<height {
            for x in 0..<width {
                let idx = (y * width + x) * 4
                let value: UInt8 = x < halfX ? 255 : 128
                bytes[idx] = value
                bytes[idx + 1] = value
                bytes[idx + 2] = value
                bytes[idx + 3] = 255
            }
        }
        return try makeImage(from: bytes, width: width, height: height)
    }

    private func makeImage(from bytes: [UInt8], width: Int, height: Int) throws -> CGImage {
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(bytes) as CFData),
              let image = CGImage(
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bitsPerPixel: 32,
                  bytesPerRow: width * 4,
                  space: colorSpace,
                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
                  provider: provider,
                  decode: nil,
                  shouldInterpolate: false,
                  intent: .defaultIntent
              ) else {
            throw NSError(domain: "HistogramTestError", code: 1)
        }
        return image
    }

    func testPureWhiteReportsFullHighlightClipping() throws {
        let image = try makeSolidImage(width: 64, height: 64, r: 255, g: 255, b: 255)
        let result = try XCTUnwrap(HistogramCalculator.calculate(from: image))

        XCTAssertEqual(result.histogram.totalPixels, 64 * 64)
        XCTAssertEqual(result.histogram.highlightClippingPercent, 100.0, accuracy: 0.01)
        XCTAssertEqual(result.histogram.shadowClippingPercent, 0.0, accuracy: 0.01)
        XCTAssertEqual(result.histogram.meanLuminance, 1.0, accuracy: 0.01)
        XCTAssertNotNil(result.clippingOverlay)
    }

    func testPureBlackReportsFullShadowClipping() throws {
        let image = try makeSolidImage(width: 64, height: 64, r: 0, g: 0, b: 0)
        let result = try XCTUnwrap(HistogramCalculator.calculate(from: image))

        XCTAssertEqual(result.histogram.shadowClippingPercent, 100.0, accuracy: 0.01)
        XCTAssertEqual(result.histogram.highlightClippingPercent, 0.0, accuracy: 0.01)
        XCTAssertEqual(result.histogram.meanLuminance, 0.0, accuracy: 0.01)
        XCTAssertNotNil(result.clippingOverlay)
    }

    func testSplitWhiteAndMidGrayImage() throws {
        let image = try makeSplitImage(width: 100, height: 50)
        let result = try XCTUnwrap(HistogramCalculator.calculate(from: image))

        XCTAssertEqual(result.histogram.highlightClippingPercent, 50.0, accuracy: 0.5)
        XCTAssertEqual(result.histogram.shadowClippingPercent, 0.0, accuracy: 0.1)
        XCTAssertNotNil(result.clippingOverlay)
    }

    func testPureRedCountsRedChannelClipping() throws {
        let image = try makeSolidImage(width: 40, height: 40, r: 255, g: 0, b: 0)
        let result = try XCTUnwrap(HistogramCalculator.calculate(from: image))

        XCTAssertEqual(result.histogram.red[255], 1600)
        XCTAssertEqual(result.histogram.highlightClippingPercent, 100.0, accuracy: 0.01)
    }

    func testNormalizedBinsIgnoresExtremeSpikes() {
        var bins = [Int](repeating: 0, count: 256)
        bins[0] = 10_000
        bins[100] = 500
        bins[150] = 250
        bins[255] = 8_000

        let hist = HistogramData(
            red: bins, green: bins, blue: bins, luminance: bins,
            totalPixels: 18_750,
            highlightClippedPixels: 8_000,
            shadowClippedPixels: 10_000
        )
        let norm = hist.normalizedBins(bins)

        XCTAssertEqual(norm.count, 256)
        XCTAssertEqual(norm[100], 1.0, accuracy: 0.0001)
        XCTAssertEqual(norm[150], 0.5, accuracy: 0.0001)
        XCTAssertEqual(norm[0], 1.0, accuracy: 0.0001)
        XCTAssertEqual(norm[255], 1.0, accuracy: 0.0001)
    }

    func testPhotoAnalysisCacheStoresAndClearsHistograms() async throws {
        let image = try makeSolidImage(width: 32, height: 32, r: 120, g: 120, b: 120)
        let cache = PhotoAnalysisCache(maxMetadataEntries: 10, maxHistogramEntries: 5)

        let first = await cache.histogram(for: "sample-1", image: image)
        XCTAssertNotNil(first)
        XCTAssertNil(first?.clippingOverlay)

        let cached = await cache.cachedHistogram(for: "sample-1")
        XCTAssertNotNil(cached)

        await cache.clear()
        let afterClear = await cache.cachedHistogram(for: "sample-1")
        XCTAssertNil(afterClear)
    }
}
