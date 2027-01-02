import Foundation
import PhotoCoachCore

public struct FolderScanResult: Sendable {
    public let folderURL: URL
    public let assets: [PhotoAsset]
    public let initialSelectionID: String?
    public let scannedRecursively: Bool

    public init(
        folderURL: URL,
        assets: [PhotoAsset],
        initialSelectionID: String?,
        scannedRecursively: Bool = false
    ) {
        self.folderURL = folderURL
        self.assets = assets
        self.initialSelectionID = initialSelectionID
        self.scannedRecursively = scannedRecursively
    }
}

public enum FolderScannerError: Error, LocalizedError, Sendable {
    case unreadableLocation(URL)
    case noSupportedPhotos(URL)

    public var errorDescription: String? {
        switch self {
        case .unreadableLocation(let url):
            return "Не удалось открыть «\(url.lastPathComponent)»."
        case .noSupportedPhotos(let url):
            return "В папке «\(url.lastPathComponent)» нет поддерживаемых фотографий."
        }
    }
}

public enum FolderScanner {
    /// Scans a photo's directory or a folder.
    /// When `includeSubfolders` is `nil`, opening a folder scans recursively across all subfolders,
    /// while opening a single file scans only its immediate parent directory.
    public static func scan(opening url: URL, includeSubfolders: Bool? = nil) throws -> FolderScanResult {
        let standardizedURL = url.standardizedFileURL
        let resourceValues: URLResourceValues
        do {
            resourceValues = try standardizedURL.resourceValues(forKeys: [.isDirectoryKey])
        } catch {
            throw FolderScannerError.unreadableLocation(standardizedURL)
        }

        let isDirectory = resourceValues.isDirectory == true
        let folderURL = isDirectory ? standardizedURL : standardizedURL.deletingLastPathComponent()
        let shouldRecurse = includeSubfolders ?? isDirectory

        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        let fileURLs: [URL]

        if shouldRecurse {
            // Confirm root folder is readable before enumerating.
            do {
                _ = try FileManager.default.contentsOfDirectory(
                    at: folderURL,
                    includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles]
                )
            } catch {
                throw FolderScannerError.unreadableLocation(folderURL)
            }

            guard let enumerator = FileManager.default.enumerator(
                at: folderURL,
                includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else {
                throw FolderScannerError.unreadableLocation(folderURL)
            }

            var collected: [URL] = []
            for case let fileURL as URL in enumerator {
                collected.append(fileURL)
            }
            fileURLs = collected
        } else {
            do {
                fileURLs = try FileManager.default.contentsOfDirectory(
                    at: folderURL,
                    includingPropertiesForKeys: keys,
                    options: [.skipsHiddenFiles, .skipsPackageDescendants]
                )
            } catch {
                throw FolderScannerError.unreadableLocation(folderURL)
            }
        }

        var entries: [FileEntry] = []
        entries.reserveCapacity(fileURLs.count)

        for fileURL in fileURLs {
            guard let values = try? fileURL.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true else {
                continue
            }
            let size = Int64(values.fileSize ?? 0)
            entries.append(
                FileEntry(
                    url: fileURL,
                    fileSizeBytes: size,
                    modificationDate: values.contentModificationDate
                )
            )
        }

        let assets = PhotoPairMerger.merge(entries: entries)

        let initialSelectionID: String?
        if !isDirectory {
            initialSelectionID = assets.first(where: { $0.contains(fileURL: standardizedURL) })?.id ?? assets.first?.id
        } else {
            initialSelectionID = assets.first?.id
        }

        return FolderScanResult(
            folderURL: folderURL,
            assets: assets,
            initialSelectionID: initialSelectionID,
            scannedRecursively: shouldRecurse
        )
    }
}
