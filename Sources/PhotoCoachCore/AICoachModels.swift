import Foundation

public enum AICoachProvider: String, CaseIterable, Sendable, Codable, Hashable {
    case gemini
    case openAICompatible

    public var displayName: String {
        switch self {
        case .gemini:
            return "Google Gemini API"
        case .openAICompatible:
            return "Ollama / OpenAI URL"
        }
    }

    public var shortName: String {
        switch self {
        case .gemini:
            return "Gemini API"
        case .openAICompatible:
            return "Ollama · OpenAI"
        }
    }
}

public struct AICoachSettings: Sendable, Codable, Hashable {
    public static let defaultGeminiModel = "gemini-3.8-flash"
    public static let defaultOpenAIBaseURL = "http://localhost:11434/v1"
    public static let defaultOpenAIModel = "gemma4:12b"

    public static let geminiModelPresets = [
        "gemini-3.8-flash",
        "gemini-4-neon",
        "gemini-4-carbon",
        "gemini-3.5-flash-lite",
        "gemini-2.5-flash"
    ]
    public static let ollamaModelPresets = [
        "gemma4:12b",
        "gemma4:e4b",
        "qwen3-vl:8b",
        "qwen3-vl:4b",
        "gemma3:12b"
    ]

    public var provider: AICoachProvider
    public var geminiModel: String
    public var openAIBaseURL: String
    public var openAIModel: String

    public init(
        provider: AICoachProvider = .gemini,
        geminiModel: String = Self.defaultGeminiModel,
        openAIBaseURL: String = Self.defaultOpenAIBaseURL,
        openAIModel: String = Self.defaultOpenAIModel
    ) {
        self.provider = provider
        self.geminiModel = geminiModel
        self.openAIBaseURL = openAIBaseURL
        self.openAIModel = openAIModel
    }

    public var activeModelName: String {
        let raw = provider == .gemini ? geminiModel : openAIModel
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty
            ? (provider == .gemini ? Self.defaultGeminiModel : Self.defaultOpenAIModel)
            : trimmed
    }

    public var activeProviderLabel: String {
        "\(provider.shortName) · \(activeModelName)"
    }
}

public struct AICoachCredentials: Sendable, Codable, Hashable {
    public var geminiAPIKey: String
    public var openAIAPIKey: String

    public init(geminiAPIKey: String = "", openAIAPIKey: String = "") {
        self.geminiAPIKey = geminiAPIKey
        self.openAIAPIKey = openAIAPIKey
    }
}

public struct AICoachSuggestedCrop: Sendable, Codable, Hashable {
    public let rect: NormalizedRect
    public let aspectLabel: String?
    public let rationale: String

    public init(rect: NormalizedRect, aspectLabel: String? = nil, rationale: String) {
        self.rect = rect
        self.aspectLabel = aspectLabel
        self.rationale = rationale
    }

    public var isMeaningful: Bool {
        rect.width >= 0.25 && rect.height >= 0.25 && rect.area <= 0.96
    }
}

public struct AICoachCritique: Sendable, Codable, Hashable {
    public let headline: String
    public let strengths: [String]
    public let improvements: [String]
    public let nextTimeTip: String
    public let suggestedCrop: AICoachSuggestedCrop?
    public let providerDisplayName: String
    public let createdAt: Date

    public init(
        headline: String,
        strengths: [String],
        improvements: [String],
        nextTimeTip: String,
        suggestedCrop: AICoachSuggestedCrop? = nil,
        providerDisplayName: String,
        createdAt: Date = Date()
    ) {
        self.headline = headline
        self.strengths = strengths
        self.improvements = improvements
        self.nextTimeTip = nextTimeTip
        self.suggestedCrop = suggestedCrop
        self.providerDisplayName = providerDisplayName
        self.createdAt = createdAt
    }
}

public struct StoredAICoachCritique: Sendable, Codable, Hashable {
    public let assetID: String
    public let directoryPath: String
    public let filePaths: [String]
    public let critique: AICoachCritique
    public let updatedAt: Date

    public init(
        assetID: String,
        directoryPath: String,
        filePaths: [String],
        critique: AICoachCritique,
        updatedAt: Date = Date()
    ) {
        self.assetID = assetID
        self.directoryPath = directoryPath
        self.filePaths = filePaths
        self.critique = critique
        self.updatedAt = updatedAt
    }
}

public enum AICoachProgressStage: String, Sendable, Hashable, Comparable {
    case preparing
    case analyzing
    case saving

    private var sortOrder: Int {
        switch self {
        case .preparing: return 0
        case .analyzing: return 1
        case .saving: return 2
        }
    }

    public static func < (lhs: AICoachProgressStage, rhs: AICoachProgressStage) -> Bool {
        lhs.sortOrder < rhs.sortOrder
    }
}

public enum AICoachProgressMath {
    public static func estimatedFraction(
        stage: AICoachProgressStage,
        elapsedSeconds: TimeInterval
    ) -> Double {
        let t = max(0, elapsedSeconds.isFinite ? elapsedSeconds : 0)
        switch stage {
        case .preparing:
            return min(0.18, 0.08 + t * 0.05)
        case .analyzing:
            return min(0.92, 0.18 + 0.74 * (1.0 - exp(-t / 10.0)))
        case .saving:
            return 0.96
        }
    }
}

public enum AICoachPromptBuilder {
    public static func buildPrompts(
        metadata: PhotoMetadata?,
        offlineReport: PhotoCoachReport?,
        vision: VisionAnalysisResult?,
        skillLevel: CoachSkillLevel,
        language: ResolvedLanguage
    ) -> (system: String, user: String) {
        let isRU = language == .russian
        let isBeginner = skillLevel == .beginner

        let toneDesc: String
        if isRU {
            toneDesc = isBeginner
                ? "Говори доброжелательно, простым и понятным новичку языком без сложного жаргона (либо коротко поясняй термины)."
                : "Говори кратко, конкретно и профессионально, по делу."
        } else {
            toneDesc = isBeginner
                ? "Use a warm, encouraging tone in plain language suitable for a beginner photographer."
                : "Be concise, direct, and technically precise for an experienced photographer."
        }

        let langRule = isRU
            ? "Отвечай СТРОГО на русском языке."
            : "Respond STRICTLY in English."

        let system = """
        You are an expert photography mentor reviewing a single photograph.
        \(langRule)
        \(toneDesc)

        Focus your review on visual aspects that EXIF alone cannot see:
        - composition (balance, rule of thirds, leading lines, framing, cropped edges, distracting background objects)
        - lighting & mood (direction, harshness, contrast, color harmony)
        - storytelling & subject clarity
        - a concrete framing/crop suggestion ONLY if it genuinely strengthens the photo.

        Do NOT contradict the offline technical EXIF findings provided in the prompt. Build on them naturally.

        Return ONLY a single valid JSON object (no markdown fences, no commentary outside JSON) with this exact schema:
        {
          "headline": "Short 1-sentence verdict (max 90 chars)",
          "strengths": ["2 to 3 concise bullets about what works well"],
          "improvements": ["1 to 3 actionable bullets on composition, light, background, or story"],
          "nextTimeTip": "1 practical tip the photographer can apply on their next shoot",
          "suggestedCrop": {
            "shouldCrop": true,
            "x": 0.08,
            "y": 0.05,
            "width": 0.84,
            "height": 0.86,
            "aspectLabel": "3:2",
            "rationale": "Brief reason why this crop improves balance"
          }
        }

        Coordinate rules for suggestedCrop:
        - Use normalized coordinates in 0.0...1.0 with top-left origin (x=0, y=0 is top-left corner).
        - `x + width <= 1.0`, `y + height <= 1.0`.
        - If the framing is already great and no crop helps, set `"shouldCrop": false`.
        - `aspectLabel` must be one of `"3:2"`, `"4:5"`, `"1:1"`, `"16:9"`, `"4:3"`, `"Free"`.
        """

        var contextLines: [String] = []
        if isRU {
            contextLines.append("Проанализируй эту фотографию и верни JSON-разбор по схеме.")
        } else {
            contextLines.append("Analyze this photograph and return the JSON critique following the schema.")
        }

        if let metadata, metadata.hasShootingMetadata {
            var exifParts: [String] = []
            if let shutter = metadata.formattedShutterSpeed { exifParts.append("Shutter: \(shutter)") }
            if let aperture = metadata.formattedAperture { exifParts.append("Aperture: \(aperture)") }
            if let iso = metadata.iso { exifParts.append("ISO: \(iso)") }
            if let focal = metadata.formattedFocalLength { exifParts.append("Focal: \(focal)") }
            if let bias = metadata.formattedExposureBias { exifParts.append("Bias: \(bias)") }
            if let camera = metadata.cameraDisplayName { exifParts.append("Camera: \(camera)") }
            if let lens = metadata.lensModel { exifParts.append("Lens: \(lens)") }
            if !exifParts.isEmpty {
                contextLines.append("EXIF: " + exifParts.joined(separator: ", "))
            }
        }

        if let report = offlineReport, !report.findings.isEmpty {
            let summaries = report.findings
                .prefix(6)
                .map { "[\($0.category.rawValue)/\($0.severity.rawValue)] \($0.title)" }
                .joined(separator: "; ")
            contextLines.append("Offline technical findings (already shown to user): \(summaries)")
        }

        if let vision {
            var visionParts: [String] = []
            let faceCount = vision.subjects.filter { $0.kind == .face }.count
            if faceCount > 0 { visionParts.append("faces=\(faceCount)") }
            if !vision.humanBodyRects.isEmpty { visionParts.append("bodies=\(vision.humanBodyRects.count)") }
            if let angle = vision.horizonAngleDegrees, vision.horizonConfidence >= 0.4 {
                visionParts.append(String(format: "horizonTilt=%.1f°", angle))
            }
            if !visionParts.isEmpty {
                contextLines.append("Vision cues: " + visionParts.joined(separator: ", "))
            }
        }

        return (system: system, user: contextLines.joined(separator: "\n"))
    }
}

public enum AICoachParseError: LocalizedError, Sendable {
    case noJSONObjectFound
    case invalidJSONPayload

    public var errorDescription: String? {
        switch self {
        case .noJSONObjectFound:
            return "Модель вернула ответ без JSON-объекта."
        case .invalidJSONPayload:
            return "Не удалось разобрать JSON-ответ от модели."
        }
    }
}

public enum AICoachResponseParser {
    private struct RawCritiquePayload: Decodable {
        let headline: String?
        let strengths: [String]?
        let improvements: [String]?
        let nextTimeTip: String?
        let suggestedCrop: RawSuggestedCrop?
    }

    private struct RawSuggestedCrop: Decodable {
        let shouldCrop: Bool?
        let x: Double?
        let y: Double?
        let width: Double?
        let height: Double?
        let aspectLabel: String?
        let rationale: String?
    }

    public static func parse(rawText: String, providerDisplayName: String) throws -> AICoachCritique {
        let jsonString = try extractJSONObjectString(from: rawText)
        guard let data = jsonString.data(using: .utf8) else {
            throw AICoachParseError.invalidJSONPayload
        }

        let decoder = JSONDecoder()
        let payload: RawCritiquePayload
        do {
            payload = try decoder.decode(RawCritiquePayload.self, from: data)
        } catch {
            throw AICoachParseError.invalidJSONPayload
        }

        let headline = cleanText(payload.headline) ?? "AI Photo Review"
        let strengths = (payload.strengths ?? []).compactMap(cleanText)
        let improvements = (payload.improvements ?? []).compactMap(cleanText)
        let nextTimeTip = cleanText(payload.nextTimeTip) ?? ""

        let suggestedCrop: AICoachSuggestedCrop?
        if let rawCrop = payload.suggestedCrop,
           rawCrop.shouldCrop != false,
           let rawX = rawCrop.x,
           let rawY = rawCrop.y,
           let rawW = rawCrop.width,
           let rawH = rawCrop.height,
           rawX.isFinite, rawY.isFinite, rawW.isFinite, rawH.isFinite {
            let maxVal = max(abs(rawX), max(abs(rawY), max(abs(rawW), abs(rawH))))
            let divisor: Double
            if maxVal > 100.0 {
                divisor = 1000.0
            } else if maxVal > 1.5 {
                divisor = 100.0
            } else {
                divisor = 1.0
            }

            let rect = NormalizedRect(
                x: rawX / divisor,
                y: rawY / divisor,
                width: rawW / divisor,
                height: rawH / divisor
            )
            let rationale = cleanText(rawCrop.rationale) ?? ""
            let aspectLabel = cleanText(rawCrop.aspectLabel)
            let candidate = AICoachSuggestedCrop(rect: rect, aspectLabel: aspectLabel, rationale: rationale)
            suggestedCrop = candidate.isMeaningful ? candidate : nil
        } else {
            suggestedCrop = nil
        }

        return AICoachCritique(
            headline: headline,
            strengths: strengths,
            improvements: improvements,
            nextTimeTip: nextTimeTip,
            suggestedCrop: suggestedCrop,
            providerDisplayName: providerDisplayName
        )
    }

    private static func extractJSONObjectString(from rawText: String) throws -> String {
        var text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
            if lines.count >= 2 {
                var trimmedLines = lines
                if trimmedLines.first?.trimmingCharacters(in: .whitespaces).hasPrefix("```") == true {
                    trimmedLines.removeFirst()
                }
                if trimmedLines.last?.trimmingCharacters(in: .whitespaces).hasPrefix("```") == true {
                    trimmedLines.removeLast()
                }
                text = trimmedLines.joined(separator: "\n")
            }
        }

        guard let start = text.firstIndex(of: "{"),
              let end = text.lastIndex(of: "}"),
              start <= end else {
            throw AICoachParseError.noJSONObjectFound
        }
        return String(text[start...end])
    }

    private static func cleanText(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

public enum AICoachModelListParser {
    private static let excludedGeminiSubstrings = [
        "embedding", "imagen", "veo", "tts", "aqa", "live", "audio"
    ]

    public static func parseGeminiModels(jsonData: Data) -> [String] {
        guard let json = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any],
              let models = json["models"] as? [[String: Any]] else {
            return []
        }

        var seen = Set<String>()
        var result: [String] = []

        for model in models {
            guard let rawName = model["name"] as? String else { continue }
            let methods = model["supportedGenerationMethods"] as? [String] ?? []
            guard methods.isEmpty || methods.contains("generateContent") else { continue }

            let name = rawName.hasPrefix("models/") ? String(rawName.dropFirst(7)) : rawName
            let lower = name.lowercased()
            guard lower.hasPrefix("gemini-") else { continue }
            guard !excludedGeminiSubstrings.contains(where: { lower.contains($0) }) else { continue }

            if seen.insert(name).inserted {
                result.append(name)
            }
        }

        return result.sorted { lhs, rhs in
            let lRank = geminiSortRank(lhs)
            let rRank = geminiSortRank(rhs)
            if lRank != rRank { return lRank > rRank }
            return lhs < rhs
        }
    }

    public static func parseOpenAIOrOllamaModels(jsonData: Data) -> [String] {
        guard let json = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else {
            return []
        }

        var seen = Set<String>()
        var result: [String] = []

        // OpenAI /v1/models format: {"data": [{"id": "..."}]}
        if let data = json["data"] as? [[String: Any]] {
            for item in data {
                guard let id = (item["id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !id.isEmpty else { continue }
                if seen.insert(id).inserted {
                    result.append(id)
                }
            }
        }

        // Ollama /api/tags format: {"models": [{"name": "..."}]}
        if let models = json["models"] as? [[String: Any]] {
            for item in models {
                guard let name = (item["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !name.isEmpty else { continue }
                if seen.insert(name).inserted {
                    result.append(name)
                }
            }
        }

        return result
    }

    private static func geminiSortRank(_ modelName: String) -> Double {
        let lower = modelName.lowercased()
        let base: Double
        if lower.hasPrefix("gemini-4") {
            base = 40.0
        } else if lower.hasPrefix("gemini-3.8") {
            base = 38.0
        } else if lower.hasPrefix("gemini-3.6") {
            base = 36.0
        } else if lower.hasPrefix("gemini-3.5") {
            base = 35.0
        } else if lower.hasPrefix("gemini-3") {
            base = 30.0
        } else if lower.hasPrefix("gemini-2.5") {
            base = 25.0
        } else if lower.hasPrefix("gemini-2") {
            base = 20.0
        } else {
            base = 10.0
        }

        if lower.contains("flash-lite") {
            return base + 0.1
        }
        if lower.contains("flash") {
            return base + 0.3
        }
        return base + 0.2
    }
}
