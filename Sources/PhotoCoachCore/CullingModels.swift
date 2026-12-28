import Foundation

public enum CullingFlag: String, Sendable, Codable, CaseIterable, Hashable {
    case unflagged
    case pick
    case reject

    public var localizedNameRU: String {
        switch self {
        case .unflagged:
            return "Без метки"
        case .pick:
            return "Лучшее"
        case .reject:
            return "Брак"
        }
    }
}

public enum FilmstripFilter: String, Sendable, Codable, CaseIterable, Hashable {
    case all
    case picks
    case issues
    case rejects

    public var localizedNameRU: String {
        switch self {
        case .all:
            return "Все"
        case .picks:
            return "Лучшее"
        case .issues:
            return "Ошибки"
        case .rejects:
            return "Брак"
        }
    }
}

public struct FolderCullingState: Sendable, Codable, Hashable {
    public let folderPath: String
    public var flagsByAssetID: [String: CullingFlag]
    public var updatedAt: Date

    public init(
        folderPath: String,
        flagsByAssetID: [String: CullingFlag] = [:],
        updatedAt: Date = Date()
    ) {
        self.folderPath = folderPath
        self.flagsByAssetID = flagsByAssetID
        self.updatedAt = updatedAt
    }

    public func flag(for assetID: String) -> CullingFlag {
        flagsByAssetID[assetID] ?? .unflagged
    }

    public mutating func setFlag(_ flag: CullingFlag, for assetID: String) {
        if flag == .unflagged {
            flagsByAssetID.removeValue(forKey: assetID)
        } else {
            flagsByAssetID[assetID] = flag
        }
        updatedAt = Date()
    }

    public mutating func removeAssets(_ assetIDs: [String]) {
        guard !assetIDs.isEmpty else { return }
        for id in assetIDs {
            flagsByAssetID.removeValue(forKey: id)
        }
        updatedAt = Date()
    }

    public var picksCount: Int {
        flagsByAssetID.values.filter { $0 == .pick }.count
    }

    public var rejectsCount: Int {
        flagsByAssetID.values.filter { $0 == .reject }.count
    }
}
