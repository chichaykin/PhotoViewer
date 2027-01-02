import Foundation

public struct LastViewedLocation: Codable, Equatable, Sendable {
    public let folderPath: String
    public let scannedRecursively: Bool
    public let selectedAssetID: String?
    public let selectedFilePaths: [String]

    public init(
        folderPath: String,
        scannedRecursively: Bool,
        selectedAssetID: String?,
        selectedFilePaths: [String]
    ) {
        self.folderPath = folderPath
        self.scannedRecursively = scannedRecursively
        self.selectedAssetID = selectedAssetID
        self.selectedFilePaths = selectedFilePaths
    }

    public init(
        folderURL: URL,
        scannedRecursively: Bool,
        selectedAsset: PhotoAsset?
    ) {
        self.init(
            folderPath: folderURL.standardizedFileURL.path,
            scannedRecursively: scannedRecursively,
            selectedAssetID: selectedAsset?.id,
            selectedFilePaths: selectedAsset?.allFileURLs.map { $0.standardizedFileURL.path } ?? []
        )
    }

    public var folderURL: URL {
        URL(fileURLWithPath: folderPath).standardizedFileURL
    }

    public func resolveInitialIndex(
        in assets: [PhotoAsset],
        fallbackSelectionID: String? = nil
    ) -> Int? {
        guard !assets.isEmpty else { return nil }

        if let selectedAssetID,
           let exactIndex = assets.firstIndex(where: { $0.id == selectedAssetID }) {
            return exactIndex
        }

        for path in selectedFilePaths {
            let fileURL = URL(fileURLWithPath: path).standardizedFileURL
            if let pathIndex = assets.firstIndex(where: { $0.contains(fileURL: fileURL) }) {
                return pathIndex
            }
        }

        if let fallbackSelectionID,
           let fallbackIndex = assets.firstIndex(where: { $0.id == fallbackSelectionID }) {
            return fallbackIndex
        }

        return 0
    }
}
