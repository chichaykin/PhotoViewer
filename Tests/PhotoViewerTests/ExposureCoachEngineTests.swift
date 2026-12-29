import Foundation
import PhotoCoachCore
import XCTest

final class ExposureCoachEngineTests: XCTestCase {
    private let engine = ExposureCoachEngine()

    private func makeBalancedHistogram(
        totalPixels: Int = 10_000,
        highlightClipped: Int = 0,
        shadowClipped: Int = 0,
        dominantBin: Int = 128,
        spreadBins: (Int, Int) = (32, 220)
    ) -> HistogramData {
        var luma = [Int](repeating: 0, count: 256)
        let edgeCount = totalPixels / 20
        luma[spreadBins.0] = edgeCount
        luma[spreadBins.1] = edgeCount
        luma[dominantBin] = max(0, totalPixels - edgeCount * 2)
        return HistogramData(
            red: luma,
            green: luma,
            blue: luma,
            luminance: luma,
            totalPixels: totalPixels,
            highlightClippedPixels: highlightClipped,
            shadowClippedPixels: shadowClipped
        )
    }

    func testSlowShutterTriggersShakeWarningAndBalancedEVAlternative() {
        let metadata = PhotoMetadata(
            exposureTimeSeconds: 1.0 / 25.0,
            fNumber: 2.8,
            iso: 200,
            focalLengthMM: 85,
            focalLength35mmEq: 85,
            maxApertureFNumber: 1.8
        )
        let profile = CameraProfile(comfortableISOCeiling: 1600, hasStabilization: false)

        let report = engine.analyze(metadata: metadata, histogram: nil, profile: profile, genre: .portrait)
        let shake = report.findings.first(where: { $0.category == .shutterShake })

        XCTAssertNotNil(shake)
        XCTAssertEqual(shake?.severity, .critical)

        guard let suggested = shake?.suggestedExposure else {
            XCTFail("Expected suggested exposure for slow shutter")
            return
        }
        XCTAssertLessThanOrEqual(suggested.shutterSeconds, 1.0 / 95.0)

        let originalEV = ExposureMath.relativeEV(shutter: 1.0 / 25.0, fNumber: 2.8, iso: 200)
        let suggestedEV = ExposureMath.relativeEV(
            shutter: suggested.shutterSeconds,
            fNumber: suggested.fNumber,
            iso: suggested.iso
        )
        XCTAssertEqual(originalEV, suggestedEV, accuracy: 0.35)
    }

    func testStabilizationPreventsShakeInStaticButNotInMotionGenre() {
        let metadata = PhotoMetadata(
            exposureTimeSeconds: 1.0 / 15.0,
            fNumber: 4.0,
            iso: 400,
            focalLengthMM: 35,
            focalLength35mmEq: 35
        )
        let stabilized = CameraProfile(comfortableISOCeiling: 1600, hasStabilization: true, stabilizationStops: 2.5)

        let staticReport = engine.analyze(metadata: metadata, histogram: nil, profile: stabilized, genre: .staticScene)
        XCTAssertNil(staticReport.findings.first(where: { $0.category == .shutterShake && $0.severity >= .warning }))

        let motionReport = engine.analyze(metadata: metadata, histogram: nil, profile: stabilized, genre: .motion)
        let motionShake = motionReport.findings.first(where: { $0.category == .shutterShake })
        XCTAssertNotNil(motionShake)
        XCTAssertEqual(motionShake?.severity, .critical)
        XCTAssertTrue(motionShake?.explanation.contains("не замораживает") == true)
    }

    func testExcessiveISOWithFastShutterSuggestsSlowerShutterAndLowerISO() {
        let metadata = PhotoMetadata(
            exposureTimeSeconds: 1.0 / 4000.0,
            fNumber: 5.6,
            iso: 6400,
            focalLengthMM: 50,
            focalLength35mmEq: 50
        )
        let profile = CameraProfile(comfortableISOCeiling: 1600, hasStabilization: false)

        let report = engine.analyze(metadata: metadata, histogram: nil, profile: profile, genre: .staticScene)
        let isoFinding = report.findings.first(where: { $0.category == .isoNoise })

        XCTAssertNotNil(isoFinding)
        XCTAssertEqual(isoFinding?.severity, .warning)

        guard let suggested = isoFinding?.suggestedExposure else {
            XCTFail("Expected lower-ISO exposure suggestion")
            return
        }
        XCTAssertLessThan(suggested.iso, 1600)
        XCTAssertGreaterThan(suggested.shutterSeconds, metadata.exposureTimeSeconds!)

        let originalEV = ExposureMath.relativeEV(shutter: 1.0 / 4000.0, fNumber: 5.6, iso: 6400)
        let suggestedEV = ExposureMath.relativeEV(
            shutter: suggested.shutterSeconds,
            fNumber: suggested.fNumber,
            iso: suggested.iso
        )
        XCTAssertEqual(originalEV, suggestedEV, accuracy: 0.35)
    }

    func testHighISOInDarkSceneEmitsReassuringTipNotWarning() {
        let metadata = PhotoMetadata(
            exposureTimeSeconds: 1.0 / 60.0,
            fNumber: 1.8,
            iso: 6400,
            focalLengthMM: 35,
            focalLength35mmEq: 35,
            maxApertureFNumber: 1.8
        )
        let profile = CameraProfile(comfortableISOCeiling: 1600, hasStabilization: false)

        let report = engine.analyze(metadata: metadata, histogram: nil, profile: profile, genre: .auto)
        let isoFinding = report.findings.first(where: { $0.category == .isoNoise })

        XCTAssertNotNil(isoFinding)
        XCTAssertEqual(isoFinding?.id, "iso.justified")
        XCTAssertEqual(isoFinding?.severity, .tip)
        XCTAssertEqual(report.actionableFindingsCount, 0)
    }

    func testDiffractionAndShallowDOFFindings() {
        let profile = CameraProfile(comfortableISOCeiling: 1600, hasStabilization: false)

        let diffractionMeta = PhotoMetadata(
            exposureTimeSeconds: 1.0 / 250.0,
            fNumber: 18.0,
            iso: 800,
            focalLengthMM: 24,
            focalLength35mmEq: 24
        )
        let diffractionReport = engine.analyze(metadata: diffractionMeta, histogram: nil, profile: profile, genre: .staticScene)
        let diffFinding = diffractionReport.findings.first(where: { $0.category == .apertureDOF })
        XCTAssertEqual(diffFinding?.id, "aperture.diffraction")
        XCTAssertEqual(diffFinding?.severity, .warning)

        let shallowMeta = PhotoMetadata(
            exposureTimeSeconds: 1.0 / 500.0,
            fNumber: 1.4,
            iso: 100,
            focalLengthMM: 50,
            focalLength35mmEq: 50
        )
        let shallowReport = engine.analyze(metadata: shallowMeta, histogram: nil, profile: profile, genre: .portrait)
        let shallowFinding = shallowReport.findings.first(where: { $0.category == .apertureDOF })
        XCTAssertEqual(shallowFinding?.id, "aperture.shallow_dof")
        XCTAssertEqual(shallowFinding?.severity, .tip)
    }

    func testHighlightClippingWithPositiveEVBias() {
        let metadata = PhotoMetadata(
            exposureTimeSeconds: 1.0 / 500.0,
            fNumber: 5.6,
            iso: 100,
            exposureBiasEV: 0.7,
            focalLengthMM: 35,
            focalLength35mmEq: 35
        )
        let histogram = makeBalancedHistogram(totalPixels: 10_000, highlightClipped: 480)
        let report = engine.analyze(metadata: metadata, histogram: histogram, profile: CameraProfile(), genre: .auto)

        let hiFinding = report.findings.first(where: { $0.category == .highlightClipping })
        XCTAssertNotNil(hiFinding)
        XCTAssertEqual(hiFinding?.severity, .critical)
        XCTAssertTrue(hiFinding?.recommendation.contains("+0.7 EV") == true)
    }

    func testWellExposedPhotoReportsNoActionableErrors() {
        let metadata = PhotoMetadata(
            exposureTimeSeconds: 1.0 / 250.0,
            fNumber: 5.6,
            iso: 200,
            exposureBiasEV: 0.0,
            focalLengthMM: 35,
            focalLength35mmEq: 52
        )
        let histogram = makeBalancedHistogram(totalPixels: 10_000, highlightClipped: 10, shadowClipped: 20)
        let report = engine.analyze(metadata: metadata, histogram: histogram, profile: CameraProfile(), genre: .auto)

        XCTAssertEqual(report.actionableFindingsCount, 0)
        XCTAssertEqual(report.overallSeverity, .good)
        XCTAssertTrue(report.findings.isEmpty)
    }

    func testLongExposureOnLowISOTreatedAsTripodTip() {
        let metadata = PhotoMetadata(
            exposureTimeSeconds: 4.0,
            fNumber: 11.0,
            iso: 100,
            focalLengthMM: 24,
            focalLength35mmEq: 24
        )
        let report = engine.analyze(metadata: metadata, histogram: nil, profile: CameraProfile(), genre: .staticScene)

        let shutterFinding = report.findings.first(where: { $0.category == .shutterShake })
        XCTAssertNotNil(shutterFinding)
        XCTAssertEqual(shutterFinding?.id, "shutter.tripod")
        XCTAssertEqual(shutterFinding?.severity, .tip)
        XCTAssertEqual(report.actionableFindingsCount, 0)
    }

    func testCropFactorInferenceForKnownCameras() {
        let profile = CameraProfile(fallbackCropPreset: .auto)

        let sonyFF = PhotoMetadata(focalLengthMM: 50, cameraMake: "SONY", cameraModel: "ILCE-7M4")
        XCTAssertEqual(profile.effectiveFocalLength35mm(for: sonyFF) ?? 0, 50.0, accuracy: 0.01)

        let canonApsC = PhotoMetadata(focalLengthMM: 50, cameraMake: "Canon", cameraModel: "EOS R10")
        XCTAssertEqual(profile.effectiveFocalLength35mm(for: canonApsC) ?? 0, 80.0, accuracy: 0.01)

        let mft = PhotoMetadata(focalLengthMM: 25, cameraMake: "OM Digital Solutions", cameraModel: "OM-1")
        XCTAssertEqual(profile.effectiveFocalLength35mm(for: mft) ?? 0, 50.0, accuracy: 0.01)

        let genericApsC = PhotoMetadata(focalLengthMM: 35, cameraMake: "FUJIFILM", cameraModel: "X-T5")
        XCTAssertEqual(profile.effectiveFocalLength35mm(for: genericApsC) ?? 0, 52.5, accuracy: 0.01)
    }

    func testBeginnerModeProvidesComparisonTableCameraRecipeMiniLessonAndGauge() {
        let metadata = PhotoMetadata(
            exposureTimeSeconds: 1.0 / 100.0,
            fNumber: 6.3,
            iso: 400,
            focalLengthMM: 144,
            focalLength35mmEq: 216
        )
        let report = engine.analyze(
            metadata: metadata,
            histogram: nil,
            vision: nil,
            profile: CameraProfile(),
            genre: .auto,
            skillLevel: .beginner,
            language: .russian
        )
        let shake = report.findings.first(where: { $0.category == .shutterShake })
        XCTAssertNotNil(shake)
        XCTAssertEqual(shake?.exposureChanges.count, 3)
        XCTAssertTrue(shake?.exposureChanges.first(where: { $0.id == "shutter" })?.didChange == true)
        XCTAssertTrue(shake?.exposureChanges.first(where: { $0.id == "iso" })?.didChange == true)
        XCTAssertNotNil(shake?.cameraRecipe)
        XCTAssertNotNil(shake?.miniLesson)
        XCTAssertNotNil(shake?.gauge)
        XCTAssertTrue((shake?.gauge?.currentPosition ?? 1) < (shake?.gauge?.targetPosition ?? 0))
        XCTAssertTrue(shake?.explanation.contains("бинокль") == true)
    }

    func testProModeReturnsConciseFindingsWithoutMiniLesson() {
        let metadata = PhotoMetadata(
            exposureTimeSeconds: 1.0 / 100.0,
            fNumber: 6.3,
            iso: 400,
            focalLengthMM: 144,
            focalLength35mmEq: 216
        )
        let report = engine.analyze(
            metadata: metadata,
            histogram: nil,
            vision: nil,
            profile: CameraProfile(),
            genre: .auto,
            skillLevel: .pro,
            language: .russian
        )
        let shake = report.findings.first(where: { $0.category == .shutterShake })
        XCTAssertNotNil(shake)
        XCTAssertTrue(shake?.exposureChanges.isEmpty == true)
        XCTAssertNil(shake?.cameraRecipe)
        XCTAssertNil(shake?.miniLesson)
        XCTAssertNotNil(shake?.gauge)
        XCTAssertTrue(shake?.explanation.contains("стопа") == true)
    }

    func testEnglishCoachOutputTranslatesTitlesChangesAndGauges() {
        let metadata = PhotoMetadata(
            exposureTimeSeconds: 1.0 / 100.0,
            fNumber: 6.3,
            iso: 400,
            focalLengthMM: 144,
            focalLength35mmEq: 216
        )
        let report = engine.analyze(
            metadata: metadata,
            histogram: nil,
            vision: nil,
            profile: CameraProfile(),
            genre: .auto,
            skillLevel: .beginner,
            language: .english
        )
        let shake = report.findings.first(where: { $0.category == .shutterShake })
        XCTAssertNotNil(shake)
        XCTAssertTrue(shake?.title.contains("zoom") == true || shake?.title.contains("blur") == true)
        XCTAssertTrue(shake?.cameraRecipe?.contains("Auto-ISO") == true)
        XCTAssertEqual(shake?.gauge?.leftLabel, "Slow (blur)")
        XCTAssertEqual(shake?.gauge?.rightLabel, "Fast (sharp)")
        XCTAssertTrue(report.formattedSafeShutter(in: .english)?.hasSuffix(" s") == true)
    }

    func testVisionConfirmedSharpSubjectSoftensShutterShakeTitle() {
        let metadata = PhotoMetadata(
            exposureTimeSeconds: 1.0 / 100.0,
            fNumber: 6.3,
            iso: 400,
            focalLengthMM: 144,
            focalLength35mmEq: 216
        )
        let sharpVision = VisionAnalysisResult(
            subjects: [
                SubjectSharpnessRegion(
                    id: "obj-0",
                    kind: .salientObject,
                    boundingBox: NormalizedRect(x: 0.3, y: 0.3, width: 0.4, height: 0.4),
                    laplacianVariance: 500,
                    sharpnessScore: 0.78,
                    sharpnessLevel: .sharp
                )
            ]
        )
        let report = engine.analyze(
            metadata: metadata,
            histogram: nil,
            vision: sharpVision,
            profile: CameraProfile(),
            genre: .auto,
            skillLevel: .beginner,
            language: .russian
        )
        let shake = report.findings.first(where: { $0.category == .shutterShake })
        XCTAssertNotNil(shake)
        XCTAssertTrue(shake?.title.contains("резкий") == true)
        XCTAssertTrue(shake?.explanation.contains("удержали камеру") == true)
    }

    func testIsoSuboptimalShutterOnlyBeginnerRussianCopyIsSpecific() {
        let metadata = PhotoMetadata(
            exposureTimeSeconds: 1.0 / 125.0,
            fNumber: 5.0,
            iso: 6400,
            focalLengthMM: 30,
            focalLength35mmEq: 30
        )
        let profile = CameraProfile(comfortableISOCeiling: 1600, hasStabilization: true)
        let report = engine.analyze(
            metadata: metadata,
            histogram: nil,
            vision: nil,
            profile: profile,
            genre: .auto,
            skillLevel: .beginner,
            language: .russian
        )
        let isoFinding = report.findings.first(where: { $0.id == "iso.suboptimal" })
        XCTAssertNotNil(isoFinding)
        XCTAssertTrue(isoFinding?.explanation.contains("1/125 с") == true)
        XCTAssertTrue(isoFinding?.explanation.contains("1/30 с") == true)
        XCTAssertFalse(isoFinding?.explanation.contains("объектив") == true)
        XCTAssertTrue(isoFinding?.recommendation.contains("1/125 с") == true)
        XCTAssertTrue(isoFinding?.recommendation.contains("1/30 с") == true)
        XCTAssertTrue(isoFinding?.recommendation.contains("1600") == true)
        XCTAssertFalse(isoFinding?.recommendation.contains("скорость затвора") == true)
        XCTAssertTrue(isoFinding?.cameraRecipe?.contains("1/30 с") == true)
        XCTAssertFalse(isoFinding?.cameraRecipe?.contains("ярком свету") == true)
        XCTAssertEqual(isoFinding?.exposureChanges.first(where: { $0.id == "shutter" })?.didChange, true)
        XCTAssertEqual(isoFinding?.exposureChanges.first(where: { $0.id == "aperture" })?.didChange, false)
        XCTAssertEqual(isoFinding?.exposureChanges.first(where: { $0.id == "iso" })?.didChange, true)
    }

    func testIsoSuboptimalApertureOnlyBeginnerRussianCopyIsSpecific() {
        let metadata = PhotoMetadata(
            exposureTimeSeconds: 1.0 / 100.0,
            fNumber: 11.0,
            iso: 6400,
            focalLengthMM: 50,
            focalLength35mmEq: 50
        )
        let profile = CameraProfile(comfortableISOCeiling: 1600, hasStabilization: false)
        let report = engine.analyze(
            metadata: metadata,
            histogram: nil,
            vision: nil,
            profile: profile,
            genre: .portrait,
            skillLevel: .beginner,
            language: .russian
        )
        let isoFinding = report.findings.first(where: { $0.id == "iso.suboptimal" })
        XCTAssertNotNil(isoFinding)
        XCTAssertTrue(isoFinding?.explanation.contains("f/11") == true)
        XCTAssertFalse(isoFinding?.explanation.contains("выдержка") == true)
        XCTAssertTrue(isoFinding?.recommendation.contains("f/11") == true)
        XCTAssertTrue(isoFinding?.recommendation.contains("f/5.6") == true)
        XCTAssertEqual(isoFinding?.exposureChanges.first(where: { $0.id == "shutter" })?.didChange, false)
        XCTAssertEqual(isoFinding?.exposureChanges.first(where: { $0.id == "aperture" })?.didChange, true)
        XCTAssertEqual(isoFinding?.exposureChanges.first(where: { $0.id == "iso" })?.didChange, true)
    }

    func testIsoSuboptimalBothShutterAndApertureBeginnerRussianCopyMentionsBoth() {
        let metadata = PhotoMetadata(
            exposureTimeSeconds: 1.0 / 500.0,
            fNumber: 11.0,
            iso: 6400,
            focalLengthMM: 50,
            focalLength35mmEq: 50
        )
        let profile = CameraProfile(comfortableISOCeiling: 1600, hasStabilization: false)
        let report = engine.analyze(
            metadata: metadata,
            histogram: nil,
            vision: nil,
            profile: profile,
            genre: .portrait,
            skillLevel: .beginner,
            language: .russian
        )
        let isoFinding = report.findings.first(where: { $0.id == "iso.suboptimal" })
        XCTAssertNotNil(isoFinding)
        XCTAssertTrue(isoFinding?.explanation.contains("1/500 с") == true)
        XCTAssertTrue(isoFinding?.explanation.contains("f/11") == true)
        XCTAssertTrue(isoFinding?.explanation.contains("f/5.6") == true)
        XCTAssertEqual(isoFinding?.exposureChanges.first(where: { $0.id == "shutter" })?.didChange, true)
        XCTAssertEqual(isoFinding?.exposureChanges.first(where: { $0.id == "aperture" })?.didChange, true)
        XCTAssertEqual(isoFinding?.exposureChanges.first(where: { $0.id == "iso" })?.didChange, true)
    }

    func testIsoSuboptimalShutterOnlyBeginnerEnglishCopyContainsExactValues() {
        let metadata = PhotoMetadata(
            exposureTimeSeconds: 1.0 / 125.0,
            fNumber: 5.0,
            iso: 6400,
            focalLengthMM: 30,
            focalLength35mmEq: 30
        )
        let profile = CameraProfile(comfortableISOCeiling: 1600, hasStabilization: true)
        let report = engine.analyze(
            metadata: metadata,
            histogram: nil,
            vision: nil,
            profile: profile,
            genre: .auto,
            skillLevel: .beginner,
            language: .english
        )
        let isoFinding = report.findings.first(where: { $0.id == "iso.suboptimal" })
        XCTAssertNotNil(isoFinding)
        XCTAssertTrue(isoFinding?.explanation.contains("1/125 s") == true)
        XCTAssertTrue(isoFinding?.explanation.contains("1/30 s") == true)
        XCTAssertTrue(isoFinding?.recommendation.contains("1/125 s") == true)
        XCTAssertTrue(isoFinding?.recommendation.contains("1/30 s") == true)
    }
}
