import CoreGraphics
import Foundation
import ImageIO
import PhotoCoachCore
import UniformTypeIdentifiers

public enum AICoachServiceError: LocalizedError, Sendable {
    case missingGeminiAPIKey
    case invalidBaseURL
    case imageEncodingFailed
    case httpError(statusCode: Int, message: String)
    case emptyResponse
    case invalidResponseFormat

    public var errorDescription: String? {
        switch self {
        case .missingGeminiAPIKey:
            return "Не указан API-ключ Gemini. Откройте настройки AI-тренера и вставьте ключ или задайте GEMINI_API_KEY."
        case .invalidBaseURL:
            return "Некорректный URL сервера Ollama / OpenAI."
        case .imageEncodingFailed:
            return "Не удалось подготовить JPEG-превью кадра для отправки."
        case .httpError(let statusCode, let message):
            let suffix = message.isEmpty ? "" : ": \(message)"
            return "Ошибка сервера (\(statusCode))\(suffix)"
        case .emptyResponse:
            return "Модель вернула пустой ответ."
        case .invalidResponseFormat:
            return "Неожиданный формат ответа от AI-сервера."
        }
    }
}

public enum AICoachService {
    private static let maxUploadEdge = 1280
    private static let uploadJPEGQuality = 0.82
    private static let requestTimeout: TimeInterval = 90
    private static let modelListTimeout: TimeInterval = 12

    public static func fetchAvailableModels(
        settings: AICoachSettings,
        credentials: AICoachCredentials
    ) async throws -> [String] {
        switch settings.provider {
        case .gemini:
            guard let apiKey = AICoachCredentialsStore.effectiveGeminiAPIKey(credentials: credentials) else {
                throw AICoachServiceError.missingGeminiAPIKey
            }
            guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models?pageSize=100") else {
                throw AICoachServiceError.invalidBaseURL
            }
            var request = URLRequest(url: url, timeoutInterval: modelListTimeout)
            request.httpMethod = "GET"
            request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")

            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw AICoachServiceError.invalidResponseFormat
            }
            guard (200...299).contains(http.statusCode) else {
                throw AICoachServiceError.httpError(
                    statusCode: http.statusCode,
                    message: extractErrorMessage(from: data)
                )
            }
            return AICoachModelListParser.parseGeminiModels(jsonData: data)

        case .openAICompatible:
            let trimmed = settings.openAIBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let baseURL = URL(string: trimmed),
                  let scheme = baseURL.scheme?.lowercased(),
                  scheme == "http" || scheme == "https",
                  baseURL.host != nil else {
                throw AICoachServiceError.invalidBaseURL
            }

            let apiKey = AICoachCredentialsStore.effectiveOpenAIAPIKey(credentials: credentials)
            let modelsURL = normalizeOpenAIModelsURL(from: baseURL)

            var request = URLRequest(url: modelsURL, timeoutInterval: modelListTimeout)
            request.httpMethod = "GET"
            if let apiKey, !apiKey.isEmpty {
                request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            }

            var lastError: Error?
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                if let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                    let parsed = AICoachModelListParser.parseOpenAIOrOllamaModels(jsonData: data)
                    if !parsed.isEmpty {
                        return parsed
                    }
                } else if let http = response as? HTTPURLResponse {
                    lastError = AICoachServiceError.httpError(
                        statusCode: http.statusCode,
                        message: extractErrorMessage(from: data)
                    )
                }
            } catch {
                lastError = error
            }

            // Fallback to Ollama native /api/tags endpoint.
            if let tagsURL = ollamaNativeTagsURL(from: baseURL) {
                var tagsRequest = URLRequest(url: tagsURL, timeoutInterval: modelListTimeout)
                tagsRequest.httpMethod = "GET"
                let (data, response) = try await URLSession.shared.data(for: tagsRequest)
                if let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                    return AICoachModelListParser.parseOpenAIOrOllamaModels(jsonData: data)
                }
                if let http = response as? HTTPURLResponse {
                    throw AICoachServiceError.httpError(
                        statusCode: http.statusCode,
                        message: extractErrorMessage(from: data)
                    )
                }
            }

            if let lastError {
                throw lastError
            }
            return []
        }
    }

    public static func analyze(
        cgImage: CGImage,
        metadata: PhotoMetadata?,
        offlineReport: PhotoCoachReport?,
        vision: VisionAnalysisResult?,
        settings: AICoachSettings,
        credentials: AICoachCredentials,
        skillLevel: CoachSkillLevel,
        language: ResolvedLanguage,
        onStageChange: (@Sendable (AICoachProgressStage) -> Void)? = nil
    ) async throws -> AICoachCritique {
        onStageChange?(.preparing)
        guard let jpegData = encodeResizedJPEG(from: cgImage, maxDimension: maxUploadEdge, quality: uploadJPEGQuality) else {
            throw AICoachServiceError.imageEncodingFailed
        }
        let base64 = jpegData.base64EncodedString()
        let prompts = AICoachPromptBuilder.buildPrompts(
            metadata: metadata,
            offlineReport: offlineReport,
            vision: vision,
            skillLevel: skillLevel,
            language: language
        )

        onStageChange?(.analyzing)
        switch settings.provider {
        case .gemini:
            guard let apiKey = AICoachCredentialsStore.effectiveGeminiAPIKey(credentials: credentials) else {
                throw AICoachServiceError.missingGeminiAPIKey
            }
            let model = settings.activeModelName
            let rawText = try await callGemini(
                apiKey: apiKey,
                model: model,
                systemPrompt: prompts.system,
                userPrompt: prompts.user,
                imageBase64: base64
            )
            return try AICoachResponseParser.parse(rawText: rawText, providerDisplayName: "Gemini · \(model)")

        case .openAICompatible:
            let model = settings.activeModelName
            let apiKey = AICoachCredentialsStore.effectiveOpenAIAPIKey(credentials: credentials)
            let rawText = try await callOpenAICompatibleOrOllama(
                baseURLString: settings.openAIBaseURL,
                apiKey: apiKey,
                model: model,
                systemPrompt: prompts.system,
                userPrompt: prompts.user,
                imageBase64: base64
            )
            return try AICoachResponseParser.parse(rawText: rawText, providerDisplayName: model)
        }
    }

    // MARK: - Gemini REST API

    private static func callGemini(
        apiKey: String,
        model: String,
        systemPrompt: String,
        userPrompt: String,
        imageBase64: String
    ) async throws -> String {
        let allowed = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))
        let encodedModel = model.addingPercentEncoding(withAllowedCharacters: allowed) ?? model
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(encodedModel):generateContent") else {
            throw AICoachServiceError.invalidBaseURL
        }

        let body: [String: Any] = [
            "system_instruction": [
                "parts": [
                    ["text": systemPrompt]
                ]
            ],
            "contents": [
                [
                    "parts": [
                        ["text": userPrompt],
                        [
                            "inline_data": [
                                "mime_type": "image/jpeg",
                                "data": imageBase64
                            ]
                        ]
                    ]
                ]
            ],
            "generationConfig": [
                "responseMimeType": "application/json",
                "temperature": 0.4
            ]
        ]

        var request = URLRequest(url: url, timeoutInterval: requestTimeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AICoachServiceError.invalidResponseFormat
        }
        guard (200...299).contains(http.statusCode) else {
            throw AICoachServiceError.httpError(
                statusCode: http.statusCode,
                message: extractErrorMessage(from: data)
            )
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let candidates = json["candidates"] as? [[String: Any]],
              let first = candidates.first,
              let content = first["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]] else {
            throw AICoachServiceError.invalidResponseFormat
        }

        let text = parts.compactMap { $0["text"] as? String }.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            throw AICoachServiceError.emptyResponse
        }
        return text
    }

    // MARK: - OpenAI-Compatible & Ollama Native Fallback

    private static func callOpenAICompatibleOrOllama(
        baseURLString: String,
        apiKey: String?,
        model: String,
        systemPrompt: String,
        userPrompt: String,
        imageBase64: String
    ) async throws -> String {
        let trimmed = baseURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let baseURL = URL(string: trimmed),
              let scheme = baseURL.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              baseURL.host != nil else {
            throw AICoachServiceError.invalidBaseURL
        }

        let openAIURL = normalizeOpenAIChatCompletionsURL(from: baseURL)

        let body: [String: Any] = [
            "model": model,
            "temperature": 0.4,
            "messages": [
                ["role": "system", "content": systemPrompt],
                [
                    "role": "user",
                    "content": [
                        ["type": "text", "text": userPrompt],
                        [
                            "type": "image_url",
                            "image_url": ["url": "data:image/jpeg;base64,\(imageBase64)"]
                        ]
                    ]
                ]
            ]
        ]

        var request = URLRequest(url: openAIURL, timeoutInterval: requestTimeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let apiKey, !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AICoachServiceError.invalidResponseFormat
        }

        // Automatic Ollama native /api/chat fallback if OpenAI-compatible route returns 404.
        if http.statusCode == 404, let ollamaURL = ollamaNativeChatURL(from: baseURL) {
            return try await callOllamaNativeChat(
                url: ollamaURL,
                model: model,
                systemPrompt: systemPrompt,
                userPrompt: userPrompt,
                imageBase64: imageBase64
            )
        }

        guard (200...299).contains(http.statusCode) else {
            throw AICoachServiceError.httpError(
                statusCode: http.statusCode,
                message: extractErrorMessage(from: data)
            )
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any] else {
            throw AICoachServiceError.invalidResponseFormat
        }

        if let text = message["content"] as? String {
            let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { throw AICoachServiceError.emptyResponse }
            return clean
        }

        if let parts = message["content"] as? [[String: Any]] {
            let text = parts.compactMap { $0["text"] as? String }.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { throw AICoachServiceError.emptyResponse }
            return text
        }

        throw AICoachServiceError.invalidResponseFormat
    }

    private static func callOllamaNativeChat(
        url: URL,
        model: String,
        systemPrompt: String,
        userPrompt: String,
        imageBase64: String
    ) async throws -> String {
        let body: [String: Any] = [
            "model": model,
            "stream": false,
            "format": "json",
            "messages": [
                ["role": "system", "content": systemPrompt],
                [
                    "role": "user",
                    "content": userPrompt,
                    "images": [imageBase64]
                ]
            ]
        ]

        var request = URLRequest(url: url, timeoutInterval: requestTimeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AICoachServiceError.invalidResponseFormat
        }
        guard (200...299).contains(http.statusCode) else {
            throw AICoachServiceError.httpError(
                statusCode: http.statusCode,
                message: extractErrorMessage(from: data)
            )
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let message = json["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw AICoachServiceError.invalidResponseFormat
        }
        let clean = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { throw AICoachServiceError.emptyResponse }
        return clean
    }

    private static func normalizeOpenAIModelsURL(from baseURL: URL) -> URL {
        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
        let path = baseURL.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if path.hasSuffix("chat/completions") {
            let trimmed = String(path.dropLast("chat/completions".count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            components?.path = "/" + (trimmed.isEmpty ? "models" : "\(trimmed)/models")
            return components?.url ?? baseURL.appendingPathComponent("models")
        }
        if path.hasSuffix("v1") {
            return baseURL.appendingPathComponent("models")
        }
        return baseURL.appendingPathComponent("v1/models")
    }

    private static func ollamaNativeTagsURL(from baseURL: URL) -> URL? {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            return nil
        }
        components.path = "/api/tags"
        components.query = nil
        components.fragment = nil
        return components.url
    }

    private static func normalizeOpenAIChatCompletionsURL(from baseURL: URL) -> URL {
        let path = baseURL.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if path.hasSuffix("chat/completions") {
            return baseURL
        }
        if path.hasSuffix("v1") {
            return baseURL.appendingPathComponent("chat/completions")
        }
        return baseURL.appendingPathComponent("v1/chat/completions")
    }

    private static func ollamaNativeChatURL(from baseURL: URL) -> URL? {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            return nil
        }
        components.path = "/api/chat"
        components.query = nil
        components.fragment = nil
        return components.url
    }

    private static func extractErrorMessage(from data: Data) -> String {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let errorDict = json["error"] as? [String: Any],
               let message = errorDict["message"] as? String {
                return String(message.prefix(240))
            }
            if let message = json["error"] as? String {
                return String(message.prefix(240))
            }
            if let message = json["message"] as? String {
                return String(message.prefix(240))
            }
        }
        let raw = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return String(raw.prefix(240))
    }

    // MARK: - JPEG Resizing

    private static func encodeResizedJPEG(from cgImage: CGImage, maxDimension: Int, quality: Double) -> Data? {
        let srcW = cgImage.width
        let srcH = cgImage.height
        guard srcW > 0, srcH > 0 else { return nil }

        let maxSide = max(srcW, srcH)
        let targetImage: CGImage
        if maxSide > maxDimension {
            let scale = Double(maxDimension) / Double(maxSide)
            let dstW = max(1, Int((Double(srcW) * scale).rounded()))
            let dstH = max(1, Int((Double(srcH) * scale).rounded()))
            guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
                  let ctx = CGContext(
                      data: nil,
                      width: dstW,
                      height: dstH,
                      bitsPerComponent: 8,
                      bytesPerRow: dstW * 4,
                      space: colorSpace,
                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
                  ) else {
                return nil
            }
            ctx.interpolationQuality = .high
            ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: dstW, height: dstH))
            guard let resized = ctx.makeImage() else { return nil }
            targetImage = resized
        } else {
            targetImage = cgImage
        }

        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else {
            return nil
        }
        let options: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        CGImageDestinationAddImage(dest, targetImage, options as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            return nil
        }
        return data as Data
    }
}
