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
}
