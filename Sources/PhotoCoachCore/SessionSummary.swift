import Foundation

public struct FolderIssueCount: Identifiable, Sendable, Codable, Hashable {
    public let id: String
    public let category: FindingCategory
    public let affectedFramesCount: Int
    public let criticalCount: Int
    public let sampleTip: String

    public init(
        id: String,
        category: FindingCategory,
        affectedFramesCount: Int,
        criticalCount: Int,
        sampleTip: String
    ) {
        self.id = id
        self.category = category
        self.affectedFramesCount = affectedFramesCount
        self.criticalCount = criticalCount
        self.sampleTip = sampleTip
    }
}

public struct SessionSummary: Sendable, Codable, Hashable {
    public let totalPhotos: Int
    public let scannedPhotos: Int
    public let photosWithMetadata: Int
    public let photosWithActionableIssues: Int
    public let photosWithCriticalIssues: Int
    public let topIssues: [FolderIssueCount]
    public let mostCommonFocalLength35mm: Int?
    public let medianISO: Int?
    public let mostUsedAperture: String?

    public init(
        totalPhotos: Int,
        scannedPhotos: Int,
        photosWithMetadata: Int,
        photosWithActionableIssues: Int,
        photosWithCriticalIssues: Int,
        topIssues: [FolderIssueCount],
        mostCommonFocalLength35mm: Int? = nil,
        medianISO: Int? = nil,
        mostUsedAperture: String? = nil
    ) {
        self.totalPhotos = totalPhotos
        self.scannedPhotos = scannedPhotos
        self.photosWithMetadata = photosWithMetadata
        self.photosWithActionableIssues = photosWithActionableIssues
        self.photosWithCriticalIssues = photosWithCriticalIssues
        self.topIssues = topIssues
        self.mostCommonFocalLength35mm = mostCommonFocalLength35mm
        self.medianISO = medianISO
        self.mostUsedAperture = mostUsedAperture
    }

    public var isScanComplete: Bool {
        scannedPhotos >= totalPhotos
    }

    public var scanProgress: Double {
        guard totalPhotos > 0 else { return 1.0 }
        return min(1.0, Double(scannedPhotos) / Double(totalPhotos))
    }
}

public enum SessionSummaryAggregator {
    public static func aggregate(
        totalPhotos: Int,
        reportsByID: [String: PhotoCoachReport],
        metadataByID: [String: PhotoMetadata],
        profile: CameraProfile
    ) -> SessionSummary {
        var issueFrameCounts: [FindingCategory: Int] = [:]
        var issueCriticalCounts: [FindingCategory: Int] = [:]
        var issueSampleTips: [FindingCategory: String] = [:]

        var actionableFrames = 0
        var criticalFrames = 0

        for report in reportsByID.values {
            let actionable = report.findings.filter { $0.severity >= .warning }
            if !actionable.isEmpty {
                actionableFrames += 1
            }
            if actionable.contains(where: { $0.severity == .critical }) {
                criticalFrames += 1
            }

            var seenCategories = Set<FindingCategory>()
            var seenCritical = Set<FindingCategory>()

            for finding in actionable {
                if seenCategories.insert(finding.category).inserted {
                    issueFrameCounts[finding.category, default: 0] += 1
                    if issueSampleTips[finding.category] == nil {
                        issueSampleTips[finding.category] = finding.recommendation
                    }
                }
                if finding.severity == .critical && seenCritical.insert(finding.category).inserted {
                    issueCriticalCounts[finding.category, default: 0] += 1
                }
            }
        }

        let topIssues: [FolderIssueCount] = issueFrameCounts
            .map { category, count in
                FolderIssueCount(
                    id: category.rawValue,
                    category: category,
                    affectedFramesCount: count,
                    criticalCount: issueCriticalCounts[category] ?? 0,
                    sampleTip: issueSampleTips[category] ?? ""
                )
            }
            .sorted { lhs, rhs in
                if lhs.affectedFramesCount != rhs.affectedFramesCount {
                    return lhs.affectedFramesCount > rhs.affectedFramesCount
                }
                if lhs.criticalCount != rhs.criticalCount {
                    return lhs.criticalCount > rhs.criticalCount
                }
                return lhs.category.rawValue < rhs.category.rawValue
            }
            .prefix(5)
            .map { $0 }

        var photosWithMetadata = 0
        var isoValues: [Int] = []
        var apertureCounts: [String: Int] = [:]
        var focalCounts: [Int: Int] = [:]

        for metadata in metadataByID.values {
            if metadata.hasShootingMetadata {
                photosWithMetadata += 1
            }
            if let iso = metadata.iso, iso > 0 {
                isoValues.append(iso)
            }
            if let aperture = metadata.formattedAperture {
                apertureCounts[aperture, default: 0] += 1
            }
            if let eq = profile.effectiveFocalLength35mm(for: metadata), eq > 0 {
                let bucket: Int
                if eq >= 20 {
                    bucket = Int((eq / 5.0).rounded() * 5.0)
                } else {
                    bucket = Int(eq.rounded())
                }
                focalCounts[bucket, default: 0] += 1
            }
        }

        let medianISO: Int?
        if isoValues.isEmpty {
            medianISO = nil
        } else {
            let sorted = isoValues.sorted()
            medianISO = sorted[sorted.count / 2]
        }

        let mostUsedAperture = apertureCounts.max { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value < rhs.value }
            return lhs.key > rhs.key
        }?.key

        let mostCommonFocal = focalCounts.max { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value < rhs.value }
            return lhs.key > rhs.key
        }?.key

        return SessionSummary(
            totalPhotos: totalPhotos,
            scannedPhotos: max(metadataByID.count, reportsByID.count),
            photosWithMetadata: photosWithMetadata,
            photosWithActionableIssues: actionableFrames,
            photosWithCriticalIssues: criticalFrames,
            topIssues: topIssues,
            mostCommonFocalLength35mm: mostCommonFocal,
            medianISO: medianISO,
            mostUsedAperture: mostUsedAperture
        )
    }
}
