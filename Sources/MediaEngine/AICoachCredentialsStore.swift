import Foundation
import PhotoCoachCore

public actor AICoachCredentialsStore {
    private let fileURL: URL

    public init(baseDirectory: URL? = nil) {
        let dir: URL
        if let baseDirectory {
            dir = baseDirectory.standardizedFileURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
            dir = appSupport.appendingPathComponent("PhotoViewer", isDirectory: true)
        }
        self.fileURL = dir.appendingPathComponent("ai_credentials.json")
    }

    public func loadCredentials() -> AICoachCredentials {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode(AICoachCredentials.self, from: data) else {
            return AICoachCredentials()
        }
        return decoded
    }

    public func saveCredentials(_ credentials: AICoachCredentials) throws {
        let parentDir = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parentDir, withIntermediateDirectories: true)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(credentials)
        try data.write(to: fileURL, options: .atomic)

        try FileManager.default.setAttributes(
            [.posixPermissions: 0o600],
            ofItemAtPath: fileURL.path
        )
    }

    public nonisolated static func effectiveGeminiAPIKey(credentials: AICoachCredentials) -> String? {
        let userKey = credentials.geminiAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !userKey.isEmpty {
            return userKey
        }
        let envKey = ProcessInfo.processInfo.environment["GEMINI_API_KEY"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (envKey?.isEmpty == false) ? envKey : nil
    }

    public nonisolated static func isUsingEnvironmentGeminiKey(credentials: AICoachCredentials) -> Bool {
        let userKey = credentials.geminiAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !userKey.isEmpty {
            return false
        }
        let envKey = ProcessInfo.processInfo.environment["GEMINI_API_KEY"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        return envKey?.isEmpty == false
    }

    public nonisolated static func effectiveOpenAIAPIKey(credentials: AICoachCredentials) -> String? {
        let userKey = credentials.openAIAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !userKey.isEmpty {
            return userKey
        }
        let envKey = ProcessInfo.processInfo.environment["OPENAI_API_KEY"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (envKey?.isEmpty == false) ? envKey : nil
    }
}
