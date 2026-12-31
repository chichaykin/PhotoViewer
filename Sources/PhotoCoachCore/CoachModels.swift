import Foundation

public enum CoachSkillLevel: String, Sendable, Codable, CaseIterable, Hashable {
    case beginner
    case pro

    public func localizedName(in language: ResolvedLanguage) -> String {
        switch self {
        case .beginner:
            return language == .russian ? "Новичок" : "Beginner"
        case .pro:
            return language == .russian ? "Про" : "Pro"
        }
    }
}

public struct ExposureChangeRow: Identifiable, Sendable, Codable, Hashable {
    public let id: String
    public let parameter: String
    public let currentValue: String
    public let suggestedValue: String
    public let reason: String
    public let didChange: Bool

    public init(
        id: String,
        parameter: String,
        currentValue: String,
        suggestedValue: String,
        reason: String,
        didChange: Bool
    ) {
        self.id = id
        self.parameter = parameter
        self.currentValue = currentValue
        self.suggestedValue = suggestedValue
        self.reason = reason
        self.didChange = didChange
    }
}

public enum GaugeDirection: String, Sendable, Codable, Hashable {
    /// Higher/rightward values are safer (e.g. shutter speed).
    case higherIsBetter
    /// Lower/leftward values are safer (e.g. ISO noise, clipping).
    case lowerIsBetter
}

public struct CoachGauge: Sendable, Codable, Hashable {
    public let leftLabel: String
    public let rightLabel: String
    public let currentLabel: String
    public let targetLabel: String
    public let currentPosition: Double
    public let targetPosition: Double
    public let direction: GaugeDirection

    public init(
        leftLabel: String,
        rightLabel: String,
        currentLabel: String,
        targetLabel: String,
        currentPosition: Double,
        targetPosition: Double,
        direction: GaugeDirection
    ) {
        self.leftLabel = leftLabel
        self.rightLabel = rightLabel
        self.currentLabel = currentLabel
        self.targetLabel = targetLabel
        self.currentPosition = min(1.0, max(0.0, currentPosition))
        self.targetPosition = min(1.0, max(0.0, targetPosition))
        self.direction = direction
    }
}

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
    case composition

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
        case .composition:
            return "Композиция"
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
    public let exposureChanges: [ExposureChangeRow]
    public let cameraRecipe: String?
    public let miniLesson: String?
    public let gauge: CoachGauge?

    public init(
        id: String,
        category: FindingCategory,
        severity: FindingSeverity,
        title: String,
        explanation: String,
        recommendation: String,
        suggestedExposure: ExposureSetting? = nil,
        exposureChanges: [ExposureChangeRow] = [],
        cameraRecipe: String? = nil,
        miniLesson: String? = nil,
        gauge: CoachGauge? = nil
    ) {
        self.id = id
        self.category = category
        self.severity = severity
        self.title = title
        self.explanation = explanation
        self.recommendation = recommendation
        self.suggestedExposure = suggestedExposure
        self.exposureChanges = exposureChanges
        self.cameraRecipe = cameraRecipe
        self.miniLesson = miniLesson
        self.gauge = gauge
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

    public func formattedSafeShutter(in language: ResolvedLanguage) -> String? {
        guard let base = formattedSafeShutter else { return nil }
        if language == .english {
            return base.replacingOccurrences(of: " с", with: " s")
        }
        return base
    }
}

public protocol PhotoAnalyzerProtocol: Sendable {
    func analyze(
        metadata: PhotoMetadata,
        histogram: HistogramData?,
        vision: VisionAnalysisResult?,
        profile: CameraProfile,
        genre: SceneGenre,
        skillLevel: CoachSkillLevel,
        language: ResolvedLanguage
    ) -> PhotoCoachReport
}

public extension PhotoAnalyzerProtocol {
    func analyze(
        metadata: PhotoMetadata,
        histogram: HistogramData?,
        vision: VisionAnalysisResult?,
        profile: CameraProfile,
        genre: SceneGenre
    ) -> PhotoCoachReport {
        analyze(
            metadata: metadata,
            histogram: histogram,
            vision: vision,
            profile: profile,
            genre: genre,
            skillLevel: .beginner,
            language: .russian
        )
    }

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
            genre: genre,
            skillLevel: .beginner,
            language: .russian
        )
    }
}
