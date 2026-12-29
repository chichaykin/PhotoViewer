import Foundation

/// Normalized rectangle with top-left origin (`0.0...1.0`).
public struct NormalizedRect: Sendable, Codable, Hashable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        let clampedX = min(1.0, max(0.0, x))
        let clampedY = min(1.0, max(0.0, y))
        self.x = clampedX
        self.y = clampedY
        self.width = min(1.0 - clampedX, max(0.0, width))
        self.height = min(1.0 - clampedY, max(0.0, height))
    }

    public var centerX: Double { x + width / 2.0 }
    public var centerY: Double { y + height / 2.0 }
    public var area: Double { width * height }
}

public enum SubjectRegionKind: String, Sendable, Codable, Hashable {
    case face
    case salientObject

    public var localizedNameRU: String {
        switch self {
        case .face:
            return "Лицо"
        case .salientObject:
            return "Объект"
        }
    }
}

public enum SharpnessLevel: String, Sendable, Codable, Hashable {
    case sharp
    case moderate
    case soft

    public var localizedNameRU: String {
        switch self {
        case .sharp:
            return "Резко"
        case .moderate:
            return "Средне"
        case .soft:
            return "Мягко"
        }
    }

    public static func from(score: Double) -> SharpnessLevel {
        if score >= 0.55 {
            return .sharp
        }
        if score >= 0.30 {
            return .moderate
        }
        return .soft
    }
}

public struct SubjectSharpnessRegion: Identifiable, Sendable, Codable, Hashable {
    public let id: String
    public let kind: SubjectRegionKind
    public let boundingBox: NormalizedRect
    public let laplacianVariance: Double
    public let sharpnessScore: Double
    public let sharpnessLevel: SharpnessLevel
    public let faceCaptureQuality: Double?
    /// Horizontal face rotation in degrees (`> 0` turned toward viewer's right / increasing `x`, `< 0` left).
    public let yawDegrees: Double?
    /// Vertical face tilt in degrees (`> 0` looking up, `< 0` looking down).
    public let pitchDegrees: Double?

    public init(
        id: String,
        kind: SubjectRegionKind,
        boundingBox: NormalizedRect,
        laplacianVariance: Double,
        sharpnessScore: Double,
        sharpnessLevel: SharpnessLevel,
        faceCaptureQuality: Double? = nil,
        yawDegrees: Double? = nil,
        pitchDegrees: Double? = nil
    ) {
        self.id = id
        self.kind = kind
        self.boundingBox = boundingBox
        self.laplacianVariance = laplacianVariance
        self.sharpnessScore = sharpnessScore
        self.sharpnessLevel = sharpnessLevel
        self.faceCaptureQuality = faceCaptureQuality
        self.yawDegrees = yawDegrees
        self.pitchDegrees = pitchDegrees
    }
}

public struct VisionAnalysisResult: Sendable, Codable, Hashable {
    public let subjects: [SubjectSharpnessRegion]
    public let backgroundSharpnessScore: Double?
    /// Signed tilt angle in degrees (`> 0` clockwise / right, `< 0` counter-clockwise / left).
    public let horizonAngleDegrees: Double?
    public let horizonConfidence: Double
    public let humanBodyRects: [NormalizedRect]

    public init(
        subjects: [SubjectSharpnessRegion],
        backgroundSharpnessScore: Double? = nil,
        horizonAngleDegrees: Double? = nil,
        horizonConfidence: Double = 0,
        humanBodyRects: [NormalizedRect] = []
    ) {
        self.subjects = subjects
        self.backgroundSharpnessScore = backgroundSharpnessScore
        self.horizonAngleDegrees = horizonAngleDegrees
        self.horizonConfidence = horizonConfidence
        self.humanBodyRects = humanBodyRects
    }

    public var primarySubject: SubjectSharpnessRegion? {
        subjects.first
    }

    public var primaryFace: SubjectSharpnessRegion? {
        subjects.first(where: { $0.kind == .face })
    }

    public var primaryFocusPoint: (x: Double, y: Double)? {
        guard let region = primaryFace ?? primarySubject else { return nil }
        return (x: region.boundingBox.centerX, y: region.boundingBox.centerY)
    }

    /// True when the main subject is noticeably sharper than its surroundings (shallow-DOF bokeh).
    public var hasDetectedBokeh: Bool {
        guard let primary = primarySubject,
              let bg = backgroundSharpnessScore else {
            return false
        }
        return primary.sharpnessScore >= 0.45 && bg < primary.sharpnessScore * 0.72
    }

    public var hasSignificantHorizonTilt: Bool {
        guard let angle = horizonAngleDegrees else { return false }
        let absAngle = abs(angle)
        return horizonConfidence >= 0.45 && absAngle >= 1.2 && absAngle <= 18.0
    }
}
