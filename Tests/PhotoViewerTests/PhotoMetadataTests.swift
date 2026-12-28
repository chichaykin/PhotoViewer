import CoreGraphics
import Foundation
import ImageIO
import MediaEngine
import PhotoCoachCore
import UniformTypeIdentifiers
import XCTest

final class PhotoMetadataTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PhotoViewerMetadataTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
    }

    func testFormattingHelpers() {
        let meta = PhotoMetadata(
            exposureTimeSeconds: 1.0 / 250.0,
            fNumber: 2.8,
            iso: 400,
            exposureBiasEV: -0.7,
            focalLengthMM: 50,
            focalLength35mmEq: 75,
            maxApertureFNumber: 1.8,
            meteringMode: .pattern,
            exposureProgram: .aperturePriority,
            cameraMake: "SONY",
            cameraModel: "SONY ILCE-7M4",
            pixelWidth: 6000,
            pixelHeight: 4000
        )

        XCTAssertEqual(meta.formattedShutterSpeed, "1/250 с")
        XCTAssertEqual(meta.formattedAperture, "f/2.8")
        XCTAssertEqual(meta.formattedMaxAperture, "f/1.8")
        XCTAssertEqual(meta.formattedISO, "ISO 400")
        XCTAssertEqual(meta.formattedExposureBias, "-0.7 EV")
        XCTAssertEqual(meta.formattedFocalLength, "50 мм (экв. 75 мм)")
        XCTAssertEqual(meta.compactExposureLine, "1/250 с · f/2.8 · ISO 400")
        XCTAssertEqual(meta.cameraDisplayName, "SONY ILCE-7M4")
        XCTAssertEqual(meta.megapixelsText, "24.0 МП")

        let longExposure = PhotoMetadata(exposureTimeSeconds: 2.0, fNumber: 8.0, exposureBiasEV: 0.0)
        XCTAssertEqual(longExposure.formattedShutterSpeed, "2 с")
        XCTAssertEqual(longExposure.formattedAperture, "f/8")
        XCTAssertEqual(longExposure.formattedExposureBias, "0 EV")

        let halfSec = PhotoMetadata(exposureTimeSeconds: 0.5)
        XCTAssertEqual(halfSec.formattedShutterSpeed, "1/2 с")

        let canon = PhotoMetadata(cameraMake: "Canon", cameraModel: "EOS R6")
        XCTAssertEqual(canon.cameraDisplayName, "Canon EOS R6")
    }

    func testParseMaxApertureFromLensModel() {
        XCTAssertEqual(PhotoMetadata.parseMaxApertureFromLensModel("FE 50mm F1.8"), 1.8)
        XCTAssertEqual(PhotoMetadata.parseMaxApertureFromLensModel("EF-S 18-55mm f/3.5-5.6 IS STM"), 3.5)
        XCTAssertEqual(PhotoMetadata.parseMaxApertureFromLensModel("Sigma 35mm 1:1.4 DG HSM"), 1.4)
        XCTAssertEqual(PhotoMetadata.parseMaxApertureFromLensModel("Zoom 24-70mm 1:2.8-4"), 2.8)
        XCTAssertNil(PhotoMetadata.parseMaxApertureFromLensModel("Unknown Manual Lens"))
    }

    func testExifReaderExtractsWrittenJpegMetadata() throws {
        let url = tempDir.appendingPathComponent("exif_sample.jpg")
        let width = 320
        let height = 240
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            XCTFail("Failed to create CGContext")
            return
        }
        ctx.setFillColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

        guard let cgImage = ctx.makeImage(),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
            XCTFail("Failed to create CGImageDestination")
            return
        }

        let exifDict: [CFString: Any] = [
            kCGImagePropertyExifExposureTime: 1.0 / 125.0,
            kCGImagePropertyExifFNumber: 4.0,
            kCGImagePropertyExifISOSpeedRatings: [800],
            kCGImagePropertyExifExposureBiasValue: -0.3,
            kCGImagePropertyExifFocalLength: 35.0,
            kCGImagePropertyExifFocalLenIn35mmFilm: 52,
            kCGImagePropertyExifMeteringMode: 5,
            kCGImagePropertyExifExposureProgram: 3,
            kCGImagePropertyExifFlash: 0,
            kCGImagePropertyExifWhiteBalance: 0,
            kCGImagePropertyExifLensModel: "XF 35mm F1.4 R",
            kCGImagePropertyExifDateTimeOriginal: "2026:10:15 17:42:10"
        ]
        let tiffDict: [CFString: Any] = [
            kCGImagePropertyTIFFMake: "FUJIFILM",
            kCGImagePropertyTIFFModel: "X-T5"
        ]
        let properties: [CFString: Any] = [
            kCGImagePropertyExifDictionary: exifDict,
            kCGImagePropertyTIFFDictionary: tiffDict
        ]

        CGImageDestinationAddImage(destination, cgImage, properties as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))

        let metadata = ExifReader.readMetadata(url: url)
        XCTAssertTrue(metadata.hasShootingMetadata)
        XCTAssertEqual(metadata.formattedShutterSpeed, "1/125 с")
        XCTAssertEqual(metadata.fNumber ?? 0, 4.0, accuracy: 0.01)
        XCTAssertEqual(metadata.iso, 800)
        XCTAssertEqual(metadata.exposureBiasEV ?? 0, -0.3, accuracy: 0.02)
        XCTAssertEqual(metadata.focalLengthMM ?? 0, 35.0, accuracy: 0.01)
        XCTAssertEqual(metadata.focalLength35mmEq, 52)
        XCTAssertEqual(metadata.meteringMode, .pattern)
        XCTAssertEqual(metadata.exposureProgram, .aperturePriority)
        XCTAssertEqual(metadata.flashFired, false)
        XCTAssertEqual(metadata.whiteBalanceAuto, true)
        XCTAssertEqual(metadata.cameraMake, "FUJIFILM")
        XCTAssertEqual(metadata.cameraModel, "X-T5")
        XCTAssertEqual(metadata.cameraDisplayName, "FUJIFILM X-T5")
        XCTAssertEqual(metadata.lensModel, "XF 35mm F1.4 R")
        XCTAssertEqual(metadata.maxApertureFNumber ?? 0, 1.4, accuracy: 0.01)
        XCTAssertEqual(metadata.pixelWidth, 320)
        XCTAssertEqual(metadata.pixelHeight, 240)
        XCTAssertNotNil(metadata.captureDate)
    }
}
