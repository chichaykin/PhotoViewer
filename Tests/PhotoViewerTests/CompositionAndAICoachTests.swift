import Foundation
import MediaEngine
import PhotoCoachCore
import XCTest

final class CompositionAndAICoachTests: XCTestCase {
    private let engine = ExposureCoachEngine()

    func testOfflineCompositionDetectsEdgeClippedFace() {
        let clippedFace = SubjectSharpnessRegion(
            id: "face-0",
            kind: .face,
            boundingBox: NormalizedRect(x: 0.35, y: 0.005, width: 0.22, height: 0.28),
            laplacianVariance: 300,
            sharpnessScore: 0.65,
            sharpnessLevel: .sharp
        )
        let vision = VisionAnalysisResult(subjects: [clippedFace])
        let report = engine.analyze(
            metadata: PhotoMetadata(exposureTimeSeconds: 1.0 / 250.0, fNumber: 4.0, iso: 200, focalLengthMM: 50),
            histogram: nil,
            vision: vision,
            profile: CameraProfile(),
            genre: .portrait,
            skillLevel: .beginner,
            language: .russian
        )

        let finding = report.findings.first(where: { $0.id == "composition.edge_clip" })
        XCTAssertNotNil(finding)
        XCTAssertEqual(finding?.category, .composition)
        XCTAssertEqual(finding?.severity, .warning)
    }

    func testOfflineCompositionDetectsInsufficientLeadRoomFromFaceYaw() {
        // Face looking right (+32° yaw) positioned near the right edge.
        let lookingRightFace = SubjectSharpnessRegion(
            id: "face-0",
            kind: .face,
            boundingBox: NormalizedRect(x: 0.72, y: 0.24, width: 0.22, height: 0.26),
            laplacianVariance: 280,
            sharpnessScore: 0.63,
            sharpnessLevel: .sharp,
            yawDegrees: 32.0
        )
        let vision = VisionAnalysisResult(subjects: [lookingRightFace])
        let report = engine.analyze(
            metadata: PhotoMetadata(exposureTimeSeconds: 1.0 / 250.0, fNumber: 2.8, iso: 200, focalLengthMM: 85),
            histogram: nil,
            vision: vision,
            profile: CameraProfile(),
            genre: .portrait,
            skillLevel: .beginner,
            language: .english
        )

        let finding = report.findings.first(where: { $0.id == "composition.lead_room" })
        XCTAssertNotNil(finding)
        XCTAssertEqual(finding?.category, .composition)
        XCTAssertEqual(finding?.severity, .warning)
        XCTAssertTrue(finding?.explanation.contains("right") == true)
    }

    func testOfflineCompositionDetectsTightHeadroomAndDeadCenterAndPassesBalancedThirds() {
        // 1. Tight headroom (not touching edge, but y < 0.05)
        let tightHeadroomFace = SubjectSharpnessRegion(
            id: "face-0",
            kind: .face,
            boundingBox: NormalizedRect(x: 0.30, y: 0.03, width: 0.20, height: 0.24),
            laplacianVariance: 300,
            sharpnessScore: 0.65,
            sharpnessLevel: .sharp
        )
        let tightReport = engine.analyze(
            metadata: PhotoMetadata(),
            histogram: nil,
            vision: VisionAnalysisResult(subjects: [tightHeadroomFace]),
            profile: CameraProfile(),
            genre: .auto,
            skillLevel: .beginner,
            language: .russian
        )
        XCTAssertNotNil(tightReport.findings.first(where: { $0.id == "composition.headroom" }))

        // 2. Dead-center framing
        let centeredSubject = SubjectSharpnessRegion(
            id: "salient-0",
            kind: .salientObject,
            boundingBox: NormalizedRect(x: 0.38, y: 0.36, width: 0.24, height: 0.28),
            laplacianVariance: 300,
            sharpnessScore: 0.65,
            sharpnessLevel: .sharp
        )
        let centerReport = engine.analyze(
            metadata: PhotoMetadata(),
            histogram: nil,
            vision: VisionAnalysisResult(subjects: [centeredSubject]),
            profile: CameraProfile(),
            genre: .auto,
            skillLevel: .beginner,
            language: .english
        )
        XCTAssertNotNil(centerReport.findings.first(where: { $0.id == "composition.dead_center" }))

        // 3. Balanced rule-of-thirds placement -> zero composition warnings/tips
        let balancedFace = SubjectSharpnessRegion(
            id: "face-0",
            kind: .face,
            boundingBox: NormalizedRect(x: 0.22, y: 0.18, width: 0.22, height: 0.26),
            laplacianVariance: 300,
            sharpnessScore: 0.65,
            sharpnessLevel: .sharp,
            yawDegrees: 25.0
        )
        let balancedReport = engine.analyze(
            metadata: PhotoMetadata(),
            histogram: nil,
            vision: VisionAnalysisResult(subjects: [balancedFace]),
            profile: CameraProfile(),
            genre: .portrait,
            skillLevel: .beginner,
            language: .russian
        )
        XCTAssertTrue(balancedReport.findings.filter { $0.category == .composition }.isEmpty)
    }

    func testAICoachResponseParserHandlesCleanJsonFencedJsonAnd1000ScaleCoordinates() throws {
        // 1. Clean JSON with normalized 0..1 coordinates
        let cleanJSON = """
        {
          "headline": "Хороший свет, стоит подрезать лишний край",
          "strengths": ["Мягкий боковой свет", "Чистый фон"],
          "improvements": ["Сдвиньте героя правее"],
          "nextTimeTip": "Попробуйте нижнюю точку съёмки",
          "suggestedCrop": {
            "shouldCrop": true,
            "x": 0.10,
            "y": 0.05,
            "width": 0.80,
            "height": 0.85,
            "aspectLabel": "4:5",
            "rationale": "Убирает пустую полосу слева"
          }
        }
        """
        let parsedClean = try AICoachResponseParser.parse(rawText: cleanJSON, providerDisplayName: "Gemini")
        XCTAssertEqual(parsedClean.strengths.count, 2)
        XCTAssertEqual(parsedClean.improvements.count, 1)
        XCTAssertEqual(parsedClean.suggestedCrop?.aspectLabel, "4:5")
        XCTAssertEqual(parsedClean.suggestedCrop?.rect.x ?? -1, 0.10, accuracy: 0.001)
        XCTAssertEqual(parsedClean.suggestedCrop?.rect.width ?? -1, 0.80, accuracy: 0.001)

        // 2. Markdown-fenced JSON with 0..1000 coordinates
        let fencedJSON = """
        Here is my review:
        ```json
        {
          "headline": "Nice portrait",
          "strengths": ["Warm expression"],
          "improvements": ["Tighter crop removes clutter"],
          "nextTimeTip": "Step closer",
          "suggestedCrop": {
            "shouldCrop": true,
            "x": 100,
            "y": 80,
            "width": 750,
            "height": 820,
            "aspectLabel": "3:2",
            "rationale": "Better balance"
          }
        }
        ```
        """
        let parsedFenced = try AICoachResponseParser.parse(rawText: fencedJSON, providerDisplayName: "Ollama")
        XCTAssertEqual(parsedFenced.suggestedCrop?.rect.x ?? -1, 0.10, accuracy: 0.001)
        XCTAssertEqual(parsedFenced.suggestedCrop?.rect.y ?? -1, 0.08, accuracy: 0.001)
        XCTAssertEqual(parsedFenced.suggestedCrop?.rect.width ?? -1, 0.75, accuracy: 0.001)
        XCTAssertEqual(parsedFenced.suggestedCrop?.rect.height ?? -1, 0.82, accuracy: 0.001)

        // 3. shouldCrop == false -> nil suggestedCrop
        let noCropJSON = """
        {
          "headline": "Great framing",
          "strengths": ["Balanced composition"],
          "improvements": [],
          "nextTimeTip": "Keep shooting",
          "suggestedCrop": { "shouldCrop": false, "x": 0.1, "y": 0.1, "width": 0.8, "height": 0.8 }
        }
        """
        let parsedNoCrop = try AICoachResponseParser.parse(rawText: noCropJSON, providerDisplayName: "Gemini")
        XCTAssertNil(parsedNoCrop.suggestedCrop)
    }

    func testAICoachCredentialsStorePersistsWith0600Permissions() async throws {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("PhotoViewerAICreds-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempDir) }

        let store = AICoachCredentialsStore(baseDirectory: tempDir)
        let creds = AICoachCredentials(geminiAPIKey: "test-gemini-key", openAIAPIKey: "test-openai-key")
        try await store.saveCredentials(creds)

        let loaded = await store.loadCredentials()
        XCTAssertEqual(loaded, creds)

        let credsFile = tempDir.appendingPathComponent("ai_credentials.json")
        let attrs = try fm.attributesOfItem(atPath: credsFile.path)
        let posix = (attrs[.posixPermissions] as? NSNumber)?.intValue
        XCTAssertEqual(posix, 0o600)
    }

    func testAICoachPromptBuilderIncludesExifFindingsAndRespectsLanguage() {
        let metadata = PhotoMetadata(exposureTimeSeconds: 1.0 / 500.0, fNumber: 2.8, iso: 400, focalLengthMM: 85)
        let report = PhotoCoachReport(
            findings: [
                CoachFinding(
                    id: "test",
                    category: .composition,
                    severity: .warning,
                    title: "Лицо обрезано краем кадра",
                    explanation: "test",
                    recommendation: "test"
                )
            ],
            overallSeverity: .warning,
            effectiveGenre: .portrait,
            safeShutterThresholdSeconds: 1.0 / 100.0,
            summaryHeadline: "test",
            hasMetadata: true
        )

        let ruPrompts = AICoachPromptBuilder.buildPrompts(
            metadata: metadata,
            offlineReport: report,
            vision: nil,
            skillLevel: .beginner,
            language: .russian
        )
        XCTAssertTrue(ruPrompts.system.contains("на русском языке"))
        XCTAssertTrue(ruPrompts.user.contains("ISO: 400"))
        XCTAssertTrue(ruPrompts.user.contains("Лицо обрезано краем кадра"))

        let enPrompts = AICoachPromptBuilder.buildPrompts(
            metadata: metadata,
            offlineReport: report,
            vision: nil,
            skillLevel: .pro,
            language: .english
        )
        XCTAssertTrue(enPrompts.system.contains("STRICTLY in English"))
        XCTAssertTrue(enPrompts.user.contains("f/2.8"))
    }

    func testAICoachModelListParserFiltersGeminiAndParsesOllamaAndOpenAI() {
        let geminiJSON = """
        {
          "models": [
            {"name": "models/gemini-2.5-flash", "supportedGenerationMethods": ["generateContent"]},
            {"name": "models/gemini-3.8-flash", "supportedGenerationMethods": ["generateContent"]},
            {"name": "models/gemini-4-neon", "supportedGenerationMethods": ["generateContent"]},
            {"name": "models/text-embedding-004", "supportedGenerationMethods": ["embedContent"]},
            {"name": "models/imagen-3.0-generate-002", "supportedGenerationMethods": ["predict"]},
            {"name": "models/gemini-2.5-flash-tts", "supportedGenerationMethods": ["generateContent"]}
          ]
        }
        """.data(using: .utf8)!

        let parsedGemini = AICoachModelListParser.parseGeminiModels(jsonData: geminiJSON)
        XCTAssertEqual(parsedGemini, ["gemini-4-neon", "gemini-3.8-flash", "gemini-2.5-flash"])

        let openAIJSON = """
        {
          "data": [
            {"id": "qwen3-vl:8b"},
            {"id": "gemma4:12b"},
            {"id": "qwen3-vl:8b"}
          ]
        }
        """.data(using: .utf8)!
        XCTAssertEqual(AICoachModelListParser.parseOpenAIOrOllamaModels(jsonData: openAIJSON), ["qwen3-vl:8b", "gemma4:12b"])

        let ollamaJSON = """
        {
          "models": [
            {"name": "gemma4:12b"},
            {"name": "qwen3-vl:4b"}
          ]
        }
        """.data(using: .utf8)!
        XCTAssertEqual(AICoachModelListParser.parseOpenAIOrOllamaModels(jsonData: ollamaJSON), ["gemma4:12b", "qwen3-vl:4b"])
    }

    func testAICoachStorePersistsLoadsAcrossFoldersAndDoesNotTouchPhotoFolder() async throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("PhotoViewerAICoachStore-\(UUID().uuidString)", isDirectory: true)
        let shootDir = tempRoot.appendingPathComponent("Shoot", isDirectory: true)
        let subDir = shootDir.appendingPathComponent("Day1", isDirectory: true)
        let storeDir = tempRoot.appendingPathComponent("AICoach", isDirectory: true)
        try fm.createDirectory(at: subDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let soloURL = subDir.appendingPathComponent("IMG_001.JPG")
        let pairRawURL = subDir.appendingPathComponent("DSC_002.ARW")
        let pairJpgURL = subDir.appendingPathComponent("DSC_002.JPG")
        try Data("solo".utf8).write(to: soloURL)
        try Data("raw".utf8).write(to: pairRawURL)
        try Data("jpg".utf8).write(to: pairJpgURL)

        let assets = PhotoPairMerger.merge(entries: [
            FileEntry(url: soloURL, fileSizeBytes: 4),
            FileEntry(url: pairRawURL, fileSizeBytes: 3),
            FileEntry(url: pairJpgURL, fileSizeBytes: 3)
        ])
        XCTAssertEqual(assets.count, 2)
        let soloAsset = try XCTUnwrap(assets.first(where: { !$0.isPairedRawAndJpeg }))
        let pairAsset = try XCTUnwrap(assets.first(where: { $0.isPairedRawAndJpeg }))

        let store = AICoachStore(baseDirectory: storeDir)
        let timestamp1 = Date(timeIntervalSince1970: 1_767_350_000)
        let soloCritique = AICoachCritique(
            headline: "Сильная диагональ",
            strengths: ["Хороший ритм"],
            improvements: ["Чуть выровнять горизонт"],
            nextTimeTip: "Подойдите на шаг ближе",
            suggestedCrop: AICoachSuggestedCrop(
                rect: PhotoCoachCore.NormalizedRect(x: 0.05, y: 0.05, width: 0.9, height: 0.85),
                aspectLabel: "3:2",
                rationale: "Убирает лишний край"
            ),
            providerDisplayName: "Gemini · gemini-3.8-flash",
            createdAt: timestamp1
        )
        let pairCritique = AICoachCritique(
            headline: "Отличный портретный свет",
            strengths: ["Чистый фон"],
            improvements: ["Добавить пространства справа"],
            nextTimeTip: "Следите за краями кадра",
            providerDisplayName: "gemma4:12b",
            createdAt: timestamp1
        )

        try await store.saveCritique(soloCritique, for: soloAsset)
        try await store.saveCritique(pairCritique, for: pairAsset)

        // Photo directory must remain completely untouched.
        let subContents = try fm.contentsOfDirectory(atPath: subDir.path).sorted()
        XCTAssertEqual(subContents, ["DSC_002.ARW", "DSC_002.JPG", "IMG_001.JPG"])

        // Loading via parent recursive scan returns both critiques.
        let recursiveLoaded = await store.loadCritiques(for: assets, pruningOrphansIn: shootDir, recursive: true)
        XCTAssertEqual(recursiveLoaded[soloAsset.id]?.headline, soloCritique.headline)
        XCTAssertEqual(recursiveLoaded[soloAsset.id]?.suggestedCrop, soloCritique.suggestedCrop)
        XCTAssertEqual(recursiveLoaded[pairAsset.id], pairCritique)

        // Loading directly from the subdirectory (non-recursive) also returns both critiques.
        let directLoaded = await store.loadCritiques(for: assets, pruningOrphansIn: subDir, recursive: false)
        XCTAssertEqual(directLoaded[soloAsset.id], soloCritique)
        XCTAssertEqual(directLoaded[pairAsset.id], pairCritique)

        // Overwriting with a refreshed critique updates persisted content.
        let refreshed = AICoachCritique(
            headline: "Обновлённый разбор",
            strengths: ["Мягкие тени"],
            improvements: [],
            nextTimeTip: "Попробуйте 85 мм",
            providerDisplayName: "Gemini · gemini-3.8-flash",
            createdAt: timestamp1.addingTimeInterval(60)
        )
        try await store.saveCritique(refreshed, for: soloAsset)
        let reloadedSolo = await store.loadCritique(for: soloAsset)
        XCTAssertEqual(reloadedSolo, refreshed)

        // Removing critiques deletes artifact files from disk.
        let soloArtifact = await store.artifactURL(forAssetID: soloAsset.id)
        let pairArtifact = await store.artifactURL(forAssetID: pairAsset.id)
        XCTAssertTrue(fm.fileExists(atPath: soloArtifact.path))
        XCTAssertTrue(fm.fileExists(atPath: pairArtifact.path))

        await store.removeCritiques(for: [soloAsset.id, pairAsset.id])
        XCTAssertFalse(fm.fileExists(atPath: soloArtifact.path))
        XCTAssertFalse(fm.fileExists(atPath: pairArtifact.path))
        let afterRemove = await store.loadCritique(for: soloAsset)
        XCTAssertNil(afterRemove)
    }

    func testAICoachStorePrunesOrphanedArtifactsWithinScannedScopeOnly() async throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("PhotoViewerAICoachPrune-\(UUID().uuidString)", isDirectory: true)
        let shootDir = tempRoot.appendingPathComponent("Shoot", isDirectory: true)
        let subA = shootDir.appendingPathComponent("SubA", isDirectory: true)
        let subB = shootDir.appendingPathComponent("SubB", isDirectory: true)
        let otherDir = tempRoot.appendingPathComponent("Other", isDirectory: true)
        let storeDir = tempRoot.appendingPathComponent("AICoach", isDirectory: true)
        try fm.createDirectory(at: subA, withIntermediateDirectories: true)
        try fm.createDirectory(at: subB, withIntermediateDirectories: true)
        try fm.createDirectory(at: otherDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let fileA = subA.appendingPathComponent("a.jpg")
        let fileB = subB.appendingPathComponent("b.jpg")
        let fileC = otherDir.appendingPathComponent("c.jpg")
        try Data("a".utf8).write(to: fileA)
        try Data("b".utf8).write(to: fileB)
        try Data("c".utf8).write(to: fileC)

        let assetA = try XCTUnwrap(PhotoPairMerger.standaloneAsset(for: FileEntry(url: fileA, fileSizeBytes: 1)))
        let assetB = try XCTUnwrap(PhotoPairMerger.standaloneAsset(for: FileEntry(url: fileB, fileSizeBytes: 1)))
        let assetC = try XCTUnwrap(PhotoPairMerger.standaloneAsset(for: FileEntry(url: fileC, fileSizeBytes: 1)))

        let store = AICoachStore(baseDirectory: storeDir)
        let baseDate = Date(timeIntervalSince1970: 1_767_350_100)
        let critiqueA = AICoachCritique(headline: "A", strengths: [], improvements: [], nextTimeTip: "", providerDisplayName: "test", createdAt: baseDate)
        let critiqueB = AICoachCritique(headline: "B", strengths: [], improvements: [], nextTimeTip: "", providerDisplayName: "test", createdAt: baseDate)
        let critiqueC = AICoachCritique(headline: "C", strengths: [], improvements: [], nextTimeTip: "", providerDisplayName: "test", createdAt: baseDate)

        try await store.saveCritique(critiqueA, for: assetA)
        try await store.saveCritique(critiqueB, for: assetB)
        try await store.saveCritique(critiqueC, for: assetC)

        let artifactA = await store.artifactURL(forAssetID: assetA.id)
        let artifactB = await store.artifactURL(forAssetID: assetB.id)
        let artifactC = await store.artifactURL(forAssetID: assetC.id)

        // Simulate external deletion of a.jpg and b.jpg (keeping c.jpg outside Shoot).
        try fm.removeItem(at: fileA)
        try fm.removeItem(at: fileB)

        // Non-recursive scan of Shoot must NOT prune artifacts inside SubA or SubB.
        _ = await store.loadCritiques(for: [], pruningOrphansIn: shootDir, recursive: false)
        XCTAssertTrue(fm.fileExists(atPath: artifactA.path))
        XCTAssertTrue(fm.fileExists(atPath: artifactB.path))
        XCTAssertTrue(fm.fileExists(atPath: artifactC.path))

        // Restore b.jpg so only a.jpg is orphaned inside Shoot.
        try Data("b".utf8).write(to: fileB)
        try fm.removeItem(at: fileC) // Also delete c.jpg outside Shoot to verify scope guard.

        let loaded = await store.loadCritiques(for: [assetB], pruningOrphansIn: shootDir, recursive: true)
        XCTAssertEqual(loaded[assetB.id], critiqueB)
        XCTAssertFalse(fm.fileExists(atPath: artifactA.path), "Orphan inside recursive scan scope should be pruned")
        XCTAssertTrue(fm.fileExists(atPath: artifactB.path), "Existing asset artifact must be preserved")
        XCTAssertTrue(fm.fileExists(atPath: artifactC.path), "Artifact outside scanned folder scope must not be touched")
    }

    func testAICoachStoreRemoveCritiquesForPairAssetAlsoRemovesPriorStandaloneArtifact() async throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("PhotoViewerAICoachPairCleanup-\(UUID().uuidString)", isDirectory: true)
        let shootDir = tempRoot.appendingPathComponent("Shoot", isDirectory: true)
        let storeDir = tempRoot.appendingPathComponent("AICoach", isDirectory: true)
        try fm.createDirectory(at: shootDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let jpgURL = shootDir.appendingPathComponent("DSC_009.JPG")
        let rawURL = shootDir.appendingPathComponent("DSC_009.ARW")
        try Data("jpg".utf8).write(to: jpgURL)
        try Data("raw".utf8).write(to: rawURL)

        let standaloneJpeg = try XCTUnwrap(PhotoPairMerger.standaloneAsset(for: FileEntry(url: jpgURL, fileSizeBytes: 3)))
        let pairedAssets = PhotoPairMerger.merge(entries: [
            FileEntry(url: jpgURL, fileSizeBytes: 3),
            FileEntry(url: rawURL, fileSizeBytes: 3)
        ])
        XCTAssertEqual(pairedAssets.count, 1)
        let pairAsset = pairedAssets[0]

        let store = AICoachStore(baseDirectory: storeDir)
        let baseDate = Date(timeIntervalSince1970: 1_767_350_200)
        let standaloneCritique = AICoachCritique(headline: "Solo", strengths: [], improvements: [], nextTimeTip: "", providerDisplayName: "test", createdAt: baseDate)
        let pairCritique = AICoachCritique(headline: "Pair", strengths: [], improvements: [], nextTimeTip: "", providerDisplayName: "test", createdAt: baseDate)

        try await store.saveCritique(standaloneCritique, for: standaloneJpeg)
        try await store.saveCritique(pairCritique, for: pairAsset)

        let standaloneArtifact = await store.artifactURL(forAssetID: standaloneJpeg.id)
        let pairArtifact = await store.artifactURL(forAssetID: pairAsset.id)
        XCTAssertTrue(fm.fileExists(atPath: standaloneArtifact.path))
        XCTAssertTrue(fm.fileExists(atPath: pairArtifact.path))

        await store.removeCritiques(for: [pairAsset])
        XCTAssertFalse(fm.fileExists(atPath: pairArtifact.path), "Pair artifact must be removed")
        XCTAssertFalse(fm.fileExists(atPath: standaloneArtifact.path), "Prior standalone JPEG artifact must also be removed")
    }

    func testAICoachProgressMathAdvancesMonotonicallyAcrossStages() {
        let prepNeg = AICoachProgressMath.estimatedFraction(stage: .preparing, elapsedSeconds: -5)
        let prepNaN = AICoachProgressMath.estimatedFraction(stage: .preparing, elapsedSeconds: .nan)
        let prep0 = AICoachProgressMath.estimatedFraction(stage: .preparing, elapsedSeconds: 0)
        let prep1 = AICoachProgressMath.estimatedFraction(stage: .preparing, elapsedSeconds: 1)
        let analyzing0 = AICoachProgressMath.estimatedFraction(stage: .analyzing, elapsedSeconds: 0)
        let analyzing10 = AICoachProgressMath.estimatedFraction(stage: .analyzing, elapsedSeconds: 10)
        let analyzing30 = AICoachProgressMath.estimatedFraction(stage: .analyzing, elapsedSeconds: 30)
        let analyzingHuge = AICoachProgressMath.estimatedFraction(stage: .analyzing, elapsedSeconds: 600)
        let saving = AICoachProgressMath.estimatedFraction(stage: .saving, elapsedSeconds: 12)

        XCTAssertLessThan(AICoachProgressStage.preparing, .analyzing)
        XCTAssertLessThan(AICoachProgressStage.analyzing, .saving)
        XCTAssertEqual(prepNeg, prep0, accuracy: 0.0001)
        XCTAssertEqual(prepNaN, prep0, accuracy: 0.0001)
        XCTAssertLessThan(prep0, prep1)
        XCTAssertLessThanOrEqual(prep1, analyzing0)
        XCTAssertLessThan(analyzing0, analyzing10)
        XCTAssertLessThan(analyzing10, analyzing30)
        XCTAssertLessThanOrEqual(analyzingHuge, 0.92)
        XCTAssertGreaterThan(saving, analyzingHuge)
        XCTAssertLessThanOrEqual(saving, 0.96)
    }
}
