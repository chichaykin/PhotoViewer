import CryptoKit
import Foundation
import PhotoCoachCore

public actor AICoachStore {
    private let critiquesDirectory: URL

    public init(baseDirectory: URL? = nil) {
        if let baseDirectory {
            self.critiquesDirectory = baseDirectory.standardizedFileURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
            self.critiquesDirectory = appSupport
                .appendingPathComponent("PhotoViewer", isDirectory: true)
                .appendingPathComponent("AICoach", isDirectory: true)
        }
    }

    public func artifactURL(forAssetID assetID: String) -> URL {
        let digest = SHA256.hash(data: Data(assetID.utf8))
        let hash = digest.map { String(format: "%02x", $0) }.joined()
        return critiquesDirectory.appendingPathComponent("\(hash).json")
    }

    public func saveCritique(_ critique: AICoachCritique, for asset: PhotoAsset) throws {
        try FileManager.default.createDirectory(at: critiquesDirectory, withIntermediateDirectories: true)
        let record = StoredAICoachCritique(
            assetID: asset.id,
            directoryPath: asset.displayURL.deletingLastPathComponent().standardizedFileURL.path,
            filePaths: asset.allFileURLs.map { $0.standardizedFileURL.path },
            critique: critique
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(record)
        let fileURL = artifactURL(forAssetID: asset.id)
        try data.write(to: fileURL, options: .atomic)
    }

    public func loadCritique(for asset: PhotoAsset) -> AICoachCritique? {
        let fileURL = artifactURL(forAssetID: asset.id)
        guard let data = try? Data(contentsOf: fileURL) else {
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode(StoredAICoachCritique.self, from: data))?.critique
    }

    public func loadCritiques(
        for assets: [PhotoAsset],
        pruningOrphansIn scannedFolderURL: URL? = nil,
        recursive: Bool = false
    ) -> [String: AICoachCritique] {
        let fm = FileManager.default
        guard let filenames = try? fm.contentsOfDirectory(atPath: critiquesDirectory.path),
              !filenames.isEmpty else {
            return [:]
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        var expectedByFilename: [String: String] = [:]
        expectedByFilename.reserveCapacity(assets.count)
        for asset in assets {
            expectedByFilename[artifactURL(forAssetID: asset.id).lastPathComponent] = asset.id
        }

        let scannedPath = scannedFolderURL?.standardizedFileURL.path
        let scannedPrefix = scannedPath.map { $0.hasSuffix("/") ? $0 : $0 + "/" }

        var result: [String: AICoachCritique] = [:]
        for filename in filenames {
            let fileURL = critiquesDirectory.appendingPathComponent(filename)
            if let assetID = expectedByFilename[filename] {
                guard let data = try? Data(contentsOf: fileURL),
                      let record = try? decoder.decode(StoredAICoachCritique.self, from: data) else {
                    continue
                }
                result[assetID] = record.critique
            } else if let scannedPath, let scannedPrefix, filename.hasSuffix(".json") {
                guard let data = try? Data(contentsOf: fileURL),
                      let record = try? decoder.decode(StoredAICoachCritique.self, from: data) else {
                    continue
                }
                let inScope: Bool
                if recursive {
                    inScope = record.directoryPath == scannedPath || record.directoryPath.hasPrefix(scannedPrefix)
                } else {
                    inScope = record.directoryPath == scannedPath
                }
                if inScope && !record.filePaths.isEmpty && record.filePaths.allSatisfy({ !fm.fileExists(atPath: $0) }) {
                    try? fm.removeItem(at: fileURL)
                }
            }
        }

        return result
    }

    public func removeCritiques(for assets: [PhotoAsset]) {
        var candidateIDs: [String] = []
        candidateIDs.reserveCapacity(assets.count * 3)
        for asset in assets {
            candidateIDs.append(asset.id)
            for fileURL in asset.allFileURLs {
                let dirPath = fileURL.deletingLastPathComponent().standardizedFileURL.path
                let standaloneID = "\(dirPath)/\(fileURL.lastPathComponent.lowercased())"
                candidateIDs.append(standaloneID)
            }
        }
        removeCritiques(for: candidateIDs)
    }

    public func removeCritiques(for assetIDs: [String]) {
        guard !assetIDs.isEmpty else { return }
        let fm = FileManager.default
        for id in Set(assetIDs) {
            let fileURL = artifactURL(forAssetID: id)
            if fm.fileExists(atPath: fileURL.path) {
                try? fm.removeItem(at: fileURL)
            }
        }
    }

    public func removeCritique(for assetID: String) {
        removeCritiques(for: [assetID])
    }
}
