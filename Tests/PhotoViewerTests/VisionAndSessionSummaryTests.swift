import CoreGraphics
import Foundation
import MediaEngine
import PhotoCoachCore
import XCTest

final class VisionAndSessionSummaryTests: XCTestCase {
    private let engine = ExposureCoachEngine()

    private func makeCheckerboardImage(width: Int, height: Int, tileSize: Int) throws -> CGImage {
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let idx = (y * width + x) * 4
                let isWhite = (((x / tileSize) + (y / tileSize)) % 2) == 0
                let v: UInt8 = isWhite ? 245 : 15
                bytes[idx] = v
                bytes[idx + 1] = v
                bytes[idx + 2] = v
                bytes[idx + 3] = 255
            }
        }
        return try makeCGImage(from: bytes, width: width, height: height)
    }

    private func makeSmoothGradientImage(width: Int, height: Int) throws -> CGImage {
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let idx = (y * width + x) * 4
                let v = UInt8((Double(x) / Double(max(1, width - 1))) * 255.0)
                bytes[idx] = v
                bytes[idx + 1] = v
                bytes[idx + 2] = v
                bytes[idx + 3] = 255
            }
        }
        return try makeCGImage(from: bytes, width: width, height: height)
    }

    private func makeCGImage(from bytes: [UInt8], width: Int, height: Int) throws -> CGImage {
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
            throw NSError(domain: "VisionTestError", code: 1)
        }
        return image
    }

    func testSharpImageScoresSignificantlyHigherThanSmoothImage() throws {
        let sharp = try makeCheckerboardImage(width: 256, height: 256, tileSize: 4)
        let smooth = try makeSmoothGradientImage(width: 256, height: 256)

        let sharpResult = VisionAnalyzer.computeSharpnessScore(in: sharp)
        let smoothResult = VisionAnalyzer.computeSharpnessScore(in: smooth)

        XCTAssertGreaterThan(sharpResult.variance, smoothResult.variance * 100.0)
        XCTAssertGreaterThan(sharpResult.score, 0.7)
        XCTAssertLessThan(smoothResult.score, 0.1)
        XCTAssertEqual(SharpnessLevel.from(score: sharpResult.score), .sharp)
        XCTAssertEqual(SharpnessLevel.from(score: smoothResult.score), .soft)
    }

    func testCoachSuppressesShallowDOFWarningWhenFaceIsSharpWithBokeh() {
        let metadata = PhotoMetadata(
            exposureTimeSeconds: 1.0 / 500.0,
            fNumber: 1.4,
            iso: 100,
            focalLengthMM: 85,
            focalLength35mmEq: 85
        )
        let vision = VisionAnalysisResult(
            subjects: [
                SubjectSharpnessRegion(
                    id: "face-0",
                    kind: .face,
                    boundingBox: NormalizedRect(x: 0.35, y: 0.2, width: 0.25, height: 0.35),
                    laplacianVariance: 420,
                    sharpnessScore: 0.72,
                    sharpnessLevel: .sharp
                )
            ],
            backgroundSharpnessScore: 0.18
        )
        XCTAssertTrue(vision.hasDetectedBokeh)

        let report = engine.analyze(metadata: metadata, histogram: nil, vision: vision, profile: CameraProfile(), genre: .portrait)
        XCTAssertNil(report.findings.first(where: { $0.id == "aperture.shallow_dof" }))
        XCTAssertNil(report.findings.first(where: { $0.category == .subjectSharpness }))
        XCTAssertEqual(report.actionableFindingsCount, 0)
    }

    func testCoachFlagsSoftFaceAtWideApertureAndMotionBlur() {
        let shallowMeta = PhotoMetadata(
            exposureTimeSeconds: 1.0 / 500.0,
            fNumber: 1.4,
            iso: 100,
            focalLengthMM: 85,
            focalLength35mmEq: 85
        )
        let softVision = VisionAnalysisResult(
            subjects: [
                SubjectSharpnessRegion(
                    id: "face-0",
                    kind: .face,
                    boundingBox: NormalizedRect(x: 0.3, y: 0.2, width: 0.3, height: 0.3),
                    laplacianVariance: 22,
                    sharpnessScore: 0.12,
                    sharpnessLevel: .soft
                )
            ]
        )

        let shallowReport = engine.analyze(metadata: shallowMeta, histogram: nil, vision: softVision, profile: CameraProfile(), genre: .portrait)
        let shallowFinding = shallowReport.findings.first(where: { $0.category == .subjectSharpness })
        XCTAssertEqual(shallowFinding?.id, "vision.face_soft_shallow_dof")
        XCTAssertEqual(shallowFinding?.severity, .warning)

        let slowMeta = PhotoMetadata(
            exposureTimeSeconds: 1.0 / 20.0,
            fNumber: 4.0,
            iso: 200,
            focalLengthMM: 85,
            focalLength35mmEq: 85
        )
        let shakeReport = engine.analyze(metadata: slowMeta, histogram: nil, vision: softVision, profile: CameraProfile(), genre: .portrait)
        let shakeFinding = shakeReport.findings.first(where: { $0.category == .subjectSharpness })
        XCTAssertEqual(shakeFinding?.id, "vision.subject_blur_shake")
        XCTAssertEqual(shakeFinding?.severity, .critical)
    }

    func testCoachDetectsSignificantHorizonTiltAndIgnoresTinyTilt() {
        let meta = PhotoMetadata(exposureTimeSeconds: 1.0 / 250.0, fNumber: 8.0, iso: 100, focalLength35mmEq: 24)

        let tinyTilt = VisionAnalysisResult(subjects: [], horizonAngleDegrees: 0.6, horizonConfidence: 0.9)
        let cleanReport = engine.analyze(metadata: meta, histogram: nil, vision: tinyTilt, profile: CameraProfile(), genre: .staticScene)
        XCTAssertNil(cleanReport.findings.first(where: { $0.category == .horizonTilt }))

        let bigTilt = VisionAnalysisResult(subjects: [], horizonAngleDegrees: -3.2, horizonConfidence: 0.85)
        let tiltReport = engine.analyze(metadata: meta, histogram: nil, vision: bigTilt, profile: CameraProfile(), genre: .staticScene)
        let tiltFinding = tiltReport.findings.first(where: { $0.category == .horizonTilt })
        XCTAssertNotNil(tiltFinding)
        XCTAssertEqual(tiltFinding?.severity, .warning)
        XCTAssertTrue(tiltFinding?.title.contains("3.2°") == true)
        XCTAssertTrue(tiltFinding?.title.contains("влево") == true)
    }

    func testSessionSummaryAggregatorComputesTopIssuesAndStats() {
        let profile = CameraProfile(comfortableISOCeiling: 1600, hasStabilization: false)
        let slowMeta = PhotoMetadata(exposureTimeSeconds: 1.0 / 15.0, fNumber: 4.0, iso: 400, focalLength35mmEq: 50)
        let highISOMeta = PhotoMetadata(exposureTimeSeconds: 1.0 / 4000.0, fNumber: 4.0, iso: 6400, focalLength35mmEq: 50)
        let cleanMeta = PhotoMetadata(exposureTimeSeconds: 1.0 / 250.0, fNumber: 5.6, iso: 200, focalLength35mmEq: 35)

        let metadataByID = ["1": slowMeta, "2": highISOMeta, "3": cleanMeta, "4": slowMeta]
        let reportsByID = metadataByID.mapValues {
            engine.analyze(metadata: $0, histogram: nil, vision: nil, profile: profile, genre: .auto)
        }

        let summary = SessionSummaryAggregator.aggregate(
            totalPhotos: 4,
            reportsByID: reportsByID,
            metadataByID: metadataByID,
            profile: profile
        )

        XCTAssertTrue(summary.isScanComplete)
        XCTAssertEqual(summary.scannedPhotos, 4)
        XCTAssertEqual(summary.photosWithMetadata, 4)
        XCTAssertEqual(summary.photosWithActionableIssues, 3)
        XCTAssertEqual(summary.mostCommonFocalLength35mm, 50)
        XCTAssertEqual(summary.mostUsedAperture, "f/4")
        XCTAssertEqual(summary.topIssues.first?.category, .shutterShake)
        XCTAssertEqual(summary.topIssues.first?.affectedFramesCount, 2)
    }
}
