import Foundation
import PhotoCoachCore

public struct FileOperationFailure: Sendable, Hashable {
    public let url: URL
    public let reason: String

    public init(url: URL, reason: String) {
        self.url = url
        self.reason = reason
    }
}

public struct TrashOperationResult: Sendable {
    public let trashedAssetIDs: [String]
    public let trashedFileCount: Int
    public let trashedResultURLs: [URL]
    public let failures: [FileOperationFailure]

    public init(
        trashedAssetIDs: [String],
        trashedFileCount: Int,
        trashedResultURLs: [URL],
        failures: [FileOperationFailure]
    ) {
        self.trashedAssetIDs = trashedAssetIDs
        self.trashedFileCount = trashedFileCount
        self.trashedResultURLs = trashedResultURLs
        self.failures = failures
    }
}

public struct ExportOperationResult: Sendable {
    public let destinationFolderURL: URL
    public let copiedFileCount: Int
    public let skippedExistingCount: Int
    public let failures: [FileOperationFailure]

    public init(
        destinationFolderURL: URL,
        copiedFileCount: Int,
        skippedExistingCount: Int,
        failures: [FileOperationFailure]
    ) {
        self.destinationFolderURL = destinationFolderURL
        self.copiedFileCount = copiedFileCount
        self.skippedExistingCount = skippedExistingCount
        self.failures = failures
    }
}

public enum FileActionsService {
    /// Safely moves all files belonging to each asset (both RAW and JPEG for pairs) into the macOS Trash.
    public static func moveToTrash(assets: [PhotoAsset]) -> TrashOperationResult {
        let fm = FileManager.default
        var trashedAssetIDs: [String] = []
        var trashedFileCount = 0
        var trashedResultURLs: [URL] = []
        var failures: [FileOperationFailure] = []

        for asset in assets {
            var assetSucceeded = true
            for fileURL in asset.allFileURLs {
                guard fm.fileExists(atPath: fileURL.path) else {
                    continue
                }
                var resultingURL: NSURL?
                do {
                    try fm.trashItem(at: fileURL, resultingItemURL: &resultingURL)
                    trashedFileCount += 1
                    if let url = resultingURL as URL? {
                        trashedResultURLs.append(url)
                    }
                } catch {
                    assetSucceeded = false
                    failures.append(FileOperationFailure(url: fileURL, reason: error.localizedDescription))
                }
            }
            if assetSucceeded {
                trashedAssetIDs.append(asset.id)
            }
        }

        return TrashOperationResult(
            trashedAssetIDs: trashedAssetIDs,
            trashedFileCount: trashedFileCount,
            trashedResultURLs: trashedResultURLs,
            failures: failures
        )
    }

    /// Non-destructively copies selected assets into `<folderURL>/<subfolderName>/`, never overwriting existing files.
    public static func copyToSelectedSubfolder(
        assets: [PhotoAsset],
        in folderURL: URL,
        subfolderName: String = "Selected",
        includeRawFiles: Bool = true
    ) throws -> ExportOperationResult {
        let fm = FileManager.default
        let destinationDir = folderURL
            .standardizedFileURL
            .appendingPathComponent(subfolderName, isDirectory: true)

        try fm.createDirectory(at: destinationDir, withIntermediateDirectories: true)

        var copiedCount = 0
        var skippedCount = 0
        var failures: [FileOperationFailure] = []

        for asset in assets {
            let sourceURLs = includeRawFiles ? asset.allFileURLs : [asset.displayURL]
            for srcURL in sourceURLs {
                guard fm.fileExists(atPath: srcURL.path) else {
                    failures.append(FileOperationFailure(url: srcURL, reason: "Файл не найден"))
                    continue
                }
                let destURL = destinationDir.appendingPathComponent(srcURL.lastPathComponent)
                if fm.fileExists(atPath: destURL.path) {
                    skippedCount += 1
                    continue
                }
                do {
                    try fm.copyItem(at: srcURL, to: destURL)
                    copiedCount += 1
                } catch {
                    failures.append(FileOperationFailure(url: srcURL, reason: error.localizedDescription))
                }
            }
        }

        return ExportOperationResult(
            destinationFolderURL: destinationDir,
            copiedFileCount: copiedCount,
            skippedExistingCount: skippedCount,
            failures: failures
        )
    }
}
