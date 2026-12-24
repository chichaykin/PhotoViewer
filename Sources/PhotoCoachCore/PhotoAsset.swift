import Foundation

public enum PhotoFormatKind: String, Sendable, Codable, Hashable, CaseIterable {
    case jpeg
    case heic
    case png
    case tiff
    case webp
    case raw
    case other
}

public enum SupportedImageFormats {
    public static let rawExtensions: Set<String> = [
        "arw", "cr2", "cr3", "nef", "nrw", "raf", "dng", "orf",
        "rw2", "pef", "srw", "iiq", "3fr", "erf", "kdc", "mrw", "x3f"
    ]

    public static let jpegExtensions: Set<String> = ["jpg", "jpeg"]
    public static let heicExtensions: Set<String> = ["heic", "heif"]
    public static let otherStandardExtensions: Set<String> = ["png", "tif", "tiff", "webp"]

    public static let allSupportedExtensions: Set<String> = rawExtensions
        .union(jpegExtensions)
        .union(heicExtensions)
        .union(otherStandardExtensions)

    public static func kind(forExtension ext: String) -> PhotoFormatKind? {
        let normalized = ext.lowercased()
        if rawExtensions.contains(normalized) { return .raw }
        if jpegExtensions.contains(normalized) { return .jpeg }
        if heicExtensions.contains(normalized) { return .heic }
        if normalized == "png" { return .png }
        if normalized == "tif" || normalized == "tiff" { return .tiff }
        if normalized == "webp" { return .webp }
        return nil
    }

    public static func isSupported(url: URL) -> Bool {
        kind(forExtension: url.pathExtension) != nil
    }
}

public struct FileEntry: Sendable, Hashable {
    public let url: URL
    public let fileSizeBytes: Int64
    public let modificationDate: Date?

    public init(url: URL, fileSizeBytes: Int64 = 0, modificationDate: Date? = nil) {
        self.url = url.standardizedFileURL
        self.fileSizeBytes = fileSizeBytes
        self.modificationDate = modificationDate
    }
}

public struct PhotoAsset: Identifiable, Hashable, Sendable {
    public let id: String
    public let displayName: String
    public let rawURL: URL?
    public let jpegURL: URL?
    public let primaryKind: PhotoFormatKind
    public let fileSizeBytes: Int64
    public let modificationDate: Date?

    public init(
        id: String,
        displayName: String,
        rawURL: URL?,
        jpegURL: URL?,
        primaryKind: PhotoFormatKind,
        fileSizeBytes: Int64,
        modificationDate: Date?
    ) {
        precondition(rawURL != nil || jpegURL != nil, "PhotoAsset requires at least one file URL")
        self.id = id
        self.displayName = displayName
        self.rawURL = rawURL?.standardizedFileURL
        self.jpegURL = jpegURL?.standardizedFileURL
        self.primaryKind = primaryKind
        self.fileSizeBytes = fileSizeBytes
        self.modificationDate = modificationDate
    }

    /// URL used for fast display rendering (companion JPEG/HEIC when paired, otherwise RAW or standalone image).
    public var displayURL: URL {
        jpegURL ?? rawURL!
    }

    /// URL preferred for reading the richest EXIF metadata (RAW when available).
    public var metadataURL: URL {
        rawURL ?? jpegURL!
    }

    /// True when the asset should be decoded using RAW preview heuristics (no companion JPEG/HEIC).
    public var displaysRawFile: Bool {
        jpegURL == nil && rawURL != nil
    }

    public var allFileURLs: [URL] {
        [rawURL, jpegURL].compactMap { $0 }
    }

    public var isPairedRawAndJpeg: Bool {
        rawURL != nil && jpegURL != nil
    }

    public var badgeLabel: String {
        if isPairedRawAndJpeg {
            let companionKind = jpegURL.flatMap { SupportedImageFormats.kind(forExtension: $0.pathExtension) }
            return companionKind == .heic ? "RAW+HEIC" : "RAW+JPG"
        }
        switch primaryKind {
        case .raw:
            return "RAW"
        case .jpeg:
            return "JPG"
        case .heic:
            return "HEIC"
        case .png:
            return "PNG"
        case .tiff:
            return "TIFF"
        case .webp:
            return "WEBP"
        case .other:
            return displayURL.pathExtension.uppercased()
        }
    }

    public func contains(fileURL: URL) -> Bool {
        let target = fileURL.standardizedFileURL.path
        return allFileURLs.contains { $0.standardizedFileURL.path == target }
    }
}
