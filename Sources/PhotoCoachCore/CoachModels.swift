import Foundation

public enum FindingSeverity: Int, Sendable, Codable, Comparable, Hashable {
    case good = 0
    case tip = 1
    case warning = 2
    case critical = 3

    public static func < (lhs: FindingSeverity, rhs: FindingSeverity) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public var localizedNameRU: String {
        switch self {
        case .good:
            return "Отлично"
        case .tip:
            return "Совет"
        case .warning:
            return "Внимание"
        case .critical:
            return "Ошибка"
        }
    }
}

public enum FindingCategory: String, Sendable, Codable, Hashable, CaseIterable {
    case shutterShake
    case isoNoise
    case apertureDOF
    case highlightClipping
    case shadowClipping
    case exposureBalance
    case subjectSharpness
    case horizonTilt

    public var localizedNameRU: String {
        switch self {
        case .shutterShake:
            return "Выдержка и смаз"
        case .isoNoise:
            return "ISO и шум"
        case .apertureDOF:
            return "Диафрагма и ГРИП"
        case .highlightClipping:
            return "Пересветы"
        case .shadowClipping:
            return "Провалы в тенях"
        case .exposureBalance:
            return "Экспозиция"
        case .subjectSharpness:
            return "Резкость объекта"
        case .horizonTilt:
            return "Горизонт"
        }
    }
}

public struct CoachFinding: Identifiable, Sendable, Codable, Hashable {
    public let id: String
    public let category: FindingCategory
    public let severity: FindingSeverity
    public let title: String
    public let explanation: String
    public let recommendation: String
    public let suggestedExposure: ExposureSetting?

    public init(
        id: String,
        category: FindingCategory,
        severity: FindingSeverity,
        title: String,
        explanation: String,
        recommendation: String,
        suggestedExposure: ExposureSetting? = nil
    ) {
        self.id = id
        self.category = category
        self.severity = severity
        self.title = title
        self.explanation = explanation
        self.recommendation = recommendation
        self.suggestedExposure = suggestedExposure
    }
}

public struct PhotoCoachReport: Sendable, Codable, Hashable {
    public let findings: [CoachFinding]
    public let overallSeverity: FindingSeverity
    public let effectiveGenre: SceneGenre
    public let safeShutterThresholdSeconds: Double?
    public let summaryHeadline: String
    public let hasMetadata: Bool

    public init(
        findings: [CoachFinding],
        overallSeverity: FindingSeverity,
        effectiveGenre: SceneGenre,
        safeShutterThresholdSeconds: Double?,
        summaryHeadline: String,
        hasMetadata: Bool
    ) {
        self.findings = findings
        self.overallSeverity = overallSeverity
        self.effectiveGenre = effectiveGenre
        self.safeShutterThresholdSeconds = safeShutterThresholdSeconds
        self.summaryHeadline = summaryHeadline
        self.hasMetadata = hasMetadata
    }

    public var actionableFindingsCount: Int {
        findings.filter { $0.severity >= .warning }.count
    }

    public var formattedSafeShutter: String? {
        guard let safeShutterThresholdSeconds else { return nil }
        return PhotoMetadata(exposureTimeSeconds: safeShutterThresholdSeconds).formattedShutterSpeed
    }
}

public protocol PhotoAnalyzerProtocol: Sendable {
    func analyze(
        metadata: PhotoMetadata,
        histogram: HistogramData?,
        vision: VisionAnalysisResult?,
        profile: CameraProfile,
        genre: SceneGenre
    ) -> PhotoCoachReport
}

public extension PhotoAnalyzerProtocol {
    func analyze(
        metadata: PhotoMetadata,
        histogram: HistogramData?,
        profile: CameraProfile,
        genre: SceneGenre
    ) -> PhotoCoachReport {
        analyze(
            metadata: metadata,
            histogram: histogram,
            vision: nil,
            profile: profile,
            genre: genre
        )
    }
}
