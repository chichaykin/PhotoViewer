import Foundation
import PhotoCoachCore

public actor CullingStore {
    private let sessionsDirectory: URL

    public init(baseDirectory: URL? = nil) {
        if let baseDirectory {
            self.sessionsDirectory = baseDirectory.standardizedFileURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
            self.sessionsDirectory = appSupport
                .appendingPathComponent("PhotoViewer", isDirectory: true)
                .appendingPathComponent("Sessions", isDirectory: true)
        }
    }

    public func loadState(for folderURL: URL) -> FolderCullingState {
        let standardizedPath = folderURL.standardizedFileURL.path
        let fileURL = sessionFileURL(forFolderPath: standardizedPath)
        guard let data = try? Data(contentsOf: fileURL) else {
            return FolderCullingState(folderPath: standardizedPath)
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode(FolderCullingState.self, from: data) {
            return decoded
        }
        return FolderCullingState(folderPath: standardizedPath)
    }

    public func saveState(_ state: FolderCullingState, for folderURL: URL) throws {
        let standardizedPath = folderURL.standardizedFileURL.path
        let fileURL = sessionFileURL(forFolderPath: standardizedPath)
        if state.flagsByAssetID.isEmpty {
            if FileManager.default.fileExists(atPath: fileURL.path) {
                try FileManager.default.removeItem(at: fileURL)
            }
            return
        }

        try FileManager.default.createDirectory(at: sessionsDirectory, withIntermediateDirectories: true)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(state)
        try data.write(to: fileURL, options: .atomic)
    }

    public func setFlag(_ flag: CullingFlag, for assetID: String, in folderURL: URL) throws -> FolderCullingState {
        var state = loadState(for: folderURL)
        state.setFlag(flag, for: assetID)
        try saveState(state, for: folderURL)
        return state
    }

    public func removeAssets(_ assetIDs: [String], in folderURL: URL) throws -> FolderCullingState {
        let standardizedPath = folderURL.standardizedFileURL.path
        let fileURL = sessionFileURL(forFolderPath: standardizedPath)
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return FolderCullingState(folderPath: standardizedPath)
        }
        var state = loadState(for: folderURL)
        state.removeAssets(assetIDs)
        try saveState(state, for: folderURL)
        return state
    }

    private func sessionFileURL(forFolderPath path: String) -> URL {
        let hash = Self.fnv1a64Hex(path)
        return sessionsDirectory.appendingPathComponent("\(hash).json")
    }

    private static func fnv1a64Hex(_ input: String) -> String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        let prime: UInt64 = 1_099_511_628_211
        for byte in input.utf8 {
            hash ^= UInt64(byte)
            hash &*= prime
        }
        return String(format: "%016llx", hash)
    }
}
