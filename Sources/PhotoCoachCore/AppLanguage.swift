import Foundation

public enum AppLanguage: String, Sendable, Codable, CaseIterable, Hashable {
    case system
    case russian
    case english

    public func resolve(preferredLanguages: [String] = Locale.preferredLanguages) -> ResolvedLanguage {
        switch self {
        case .russian:
            return .russian
        case .english:
            return .english
        case .system:
            if let first = preferredLanguages.first?.lowercased(), first.hasPrefix("ru") {
                return .russian
            }
            return .english
        }
    }

    public func displayName(in resolved: ResolvedLanguage) -> String {
        switch self {
        case .system:
            return resolved == .russian ? "Системный" : "System"
        case .russian:
            return "Русский"
        case .english:
            return "English"
        }
    }
}

public enum ResolvedLanguage: String, Sendable, Codable, Hashable {
    case russian
    case english

    public var shortCode: String {
        self == .russian ? "RU" : "EN"
    }
}

public extension SceneGenre {
    func localizedName(in language: ResolvedLanguage) -> String {
        guard language == .english else { return localizedNameRU }
        switch self {
        case .auto:
            return "Auto"
        case .staticScene:
            return "Static"
        case .portrait:
            return "Portrait"
        case .motion:
            return "Motion"
        }
    }

    func shortDescription(in language: ResolvedLanguage) -> String {
        guard language == .english else { return shortDescriptionRU }
        switch self {
        case .auto:
            return "Auto-detect genre from EXIF (handheld floor 1/60 s, or 1/30 s with IBIS/OIS)"
        case .staticScene:
            return "Landscapes, architecture, still life: full stabilization benefit applied"
        case .portrait:
            return "People and portraits: shutter speed capped at 1/100 s to avoid subject movement"
        case .motion:
            return "Action, kids, sports: shutter speed capped at 1/320 s (stabilization does not freeze motion)"
        }
    }
}

public extension SensorCropPreset {
    func localizedName(in language: ResolvedLanguage) -> String {
        guard language == .english else { return localizedNameRU }
        switch self {
        case .auto:
            return "Auto (from EXIF)"
        case .fullFrame:
            return "Full Frame (1.0×)"
        case .apsC:
            return "APS-C (1.5×)"
        case .apsCCanon:
            return "APS-C Canon (1.6×)"
        case .microFourThirds:
            return "Micro 4/3 (2.0×)"
        case .oneInch:
            return "1-inch (2.7×)"
        }
    }
}

public extension HistogramChannel {
    func localizedName(in language: ResolvedLanguage) -> String {
        guard language == .english else { return localizedNameRU }
        switch self {
        case .all:
            return "All"
        case .rgb:
            return "RGB"
        case .luminance:
            return "Luma"
        }
    }
}

public extension CullingFlag {
    func localizedName(in language: ResolvedLanguage) -> String {
        guard language == .english else { return localizedNameRU }
        switch self {
        case .unflagged:
            return "Unflagged"
        case .pick:
            return "Pick"
        case .reject:
            return "Reject"
        }
    }
}

public extension FilmstripFilter {
    func localizedName(in language: ResolvedLanguage) -> String {
        guard language == .english else { return localizedNameRU }
        switch self {
        case .all:
            return "All"
        case .picks:
            return "Picks"
        case .issues:
            return "Issues"
        case .rejects:
            return "Rejects"
        }
    }
}

public extension FindingCategory {
    func localizedName(in language: ResolvedLanguage) -> String {
        guard language == .english else { return localizedNameRU }
        switch self {
        case .shutterShake:
            return "Shutter & Shake"
        case .isoNoise:
            return "ISO & Noise"
        case .apertureDOF:
            return "Aperture & DOF"
        case .highlightClipping:
            return "Highlight Clipping"
        case .shadowClipping:
            return "Shadow Clipping"
        case .exposureBalance:
            return "Exposure Balance"
        case .subjectSharpness:
            return "Subject Sharpness"
        case .horizonTilt:
            return "Horizon Tilt"
        case .composition:
            return "Composition"
        }
    }
}

public extension MeteringMode {
    func localizedName(in language: ResolvedLanguage) -> String {
        guard language == .english else { return localizedNameRU }
        switch self {
        case .unknown:
            return "Unknown"
        case .average:
            return "Average"
        case .centerWeighted:
            return "Center-weighted"
        case .spot:
            return "Spot"
        case .multiSpot:
            return "Multi-spot"
        case .pattern:
            return "Evaluative / Matrix"
        case .partial:
            return "Partial"
        case .other:
            return "Other"
        }
    }
}

public extension ExposureProgram {
    func localizedName(in language: ResolvedLanguage) -> String {
        guard language == .english else { return localizedNameRU }
        switch self {
        case .unknown:
            return "Unknown"
        case .manual:
            return "Manual (M)"
        case .normal:
            return "Program (P)"
        case .aperturePriority:
            return "Aperture Priority (A/Av)"
        case .shutterPriority:
            return "Shutter Priority (S/Tv)"
        case .creative:
            return "Creative"
        case .action:
            return "Action / Sports"
        case .portrait:
            return "Portrait"
        case .landscape:
            return "Landscape"
        }
    }
}
