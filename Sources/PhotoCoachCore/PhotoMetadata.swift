import Foundation

public enum MeteringMode: Int, Sendable, Codable, Hashable {
    case unknown = 0
    case average = 1
    case centerWeighted = 2
    case spot = 3
    case multiSpot = 4
    case pattern = 5
    case partial = 6
    case other = 255

    public var localizedNameRU: String {
        switch self {
        case .unknown:
            return "Неизвестно"
        case .average:
            return "Средний"
        case .centerWeighted:
            return "Центровзвешенный"
        case .spot:
            return "Точечный"
        case .multiSpot:
            return "Мультиточечный"
        case .pattern:
            return "Матричный (оценочный)"
        case .partial:
            return "Частичный"
        case .other:
            return "Другой"
        }
    }
}

public enum ExposureProgram: Int, Sendable, Codable, Hashable {
    case unknown = 0
    case manual = 1
    case normal = 2
    case aperturePriority = 3
    case shutterPriority = 4
    case creative = 5
    case action = 6
    case portrait = 7
    case landscape = 8

    public var localizedNameRU: String {
        switch self {
        case .unknown:
            return "Неизвестно"
        case .manual:
            return "Ручной (M)"
        case .normal:
            return "Программный (P)"
        case .aperturePriority:
            return "Приоритет диафрагмы (A/Av)"
        case .shutterPriority:
            return "Приоритет выдержки (S/Tv)"
        case .creative:
            return "Творческий"
        case .action:
            return "Спорт / движение"
        case .portrait:
            return "Портрет"
        case .landscape:
            return "Пейзаж"
        }
    }

    public var shortCode: String {
        switch self {
        case .manual:
            return "M"
        case .normal:
            return "P"
        case .aperturePriority:
            return "A"
        case .shutterPriority:
            return "S"
        case .creative:
            return "CR"
        case .action:
            return "AC"
        case .portrait:
            return "PT"
        case .landscape:
            return "LS"
        case .unknown:
            return "—"
        }
    }
}

public struct PhotoMetadata: Sendable, Codable, Hashable {
    public let exposureTimeSeconds: Double?
    public let fNumber: Double?
    public let iso: Int?
    public let exposureBiasEV: Double?
    public let focalLengthMM: Double?
    public let focalLength35mmEq: Int?
    public let maxApertureFNumber: Double?
    public let meteringMode: MeteringMode?
    public let exposureProgram: ExposureProgram?
    public let flashFired: Bool?
    public let whiteBalanceAuto: Bool?
    public let cameraMake: String?
    public let cameraModel: String?
    public let lensMake: String?
    public let lensModel: String?
    public let captureDate: Date?
    public let pixelWidth: Int?
    public let pixelHeight: Int?
    public let colorProfileName: String?

    public init(
        exposureTimeSeconds: Double? = nil,
        fNumber: Double? = nil,
        iso: Int? = nil,
        exposureBiasEV: Double? = nil,
        focalLengthMM: Double? = nil,
        focalLength35mmEq: Int? = nil,
        maxApertureFNumber: Double? = nil,
        meteringMode: MeteringMode? = nil,
        exposureProgram: ExposureProgram? = nil,
        flashFired: Bool? = nil,
        whiteBalanceAuto: Bool? = nil,
        cameraMake: String? = nil,
        cameraModel: String? = nil,
        lensMake: String? = nil,
        lensModel: String? = nil,
        captureDate: Date? = nil,
        pixelWidth: Int? = nil,
        pixelHeight: Int? = nil,
        colorProfileName: String? = nil
    ) {
        self.exposureTimeSeconds = exposureTimeSeconds
        self.fNumber = fNumber
        self.iso = iso
        self.exposureBiasEV = exposureBiasEV
        self.focalLengthMM = focalLengthMM
        self.focalLength35mmEq = focalLength35mmEq
        self.maxApertureFNumber = maxApertureFNumber
        self.meteringMode = meteringMode
        self.exposureProgram = exposureProgram
        self.flashFired = flashFired
        self.whiteBalanceAuto = whiteBalanceAuto
        self.cameraMake = cameraMake
        self.cameraModel = cameraModel
        self.lensMake = lensMake
        self.lensModel = lensModel
        self.captureDate = captureDate
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.colorProfileName = colorProfileName
    }

    public var hasShootingMetadata: Bool {
        exposureTimeSeconds != nil
            || fNumber != nil
            || iso != nil
            || exposureBiasEV != nil
            || focalLengthMM != nil
            || focalLength35mmEq != nil
            || cameraMake != nil
            || cameraModel != nil
            || lensModel != nil
            || meteringMode != nil
            || exposureProgram != nil
            || captureDate != nil
    }

    public var formattedShutterSpeed: String? {
        guard let t = exposureTimeSeconds, t > 0, t.isFinite else { return nil }
        if t >= 1.0 {
            if abs(t - t.rounded()) < 0.05 {
                return "\(Int(t.rounded())) с"
            }
            return String(format: "%.1f с", t)
        }
        if t >= 0.5 {
            if abs(t - 0.5) < 0.02 {
                return "1/2 с"
            }
            return String(format: "%.1f с", t)
        }
        let denominator = max(1, Int((1.0 / t).rounded()))
        return "1/\(denominator) с"
    }

    public var formattedAperture: String? {
        Self.formatFNumber(fNumber)
    }

    public var formattedMaxAperture: String? {
        Self.formatFNumber(maxApertureFNumber)
    }

    public var formattedISO: String? {
        guard let iso, iso > 0 else { return nil }
        return "ISO \(iso)"
    }

    public var formattedExposureBias: String? {
        guard let ev = exposureBiasEV, ev.isFinite else { return nil }
        if abs(ev) < 0.05 {
            return "0 EV"
        }
        return String(format: "%+.1f EV", ev)
    }

    public var formattedFocalLength: String? {
        switch (focalLengthMM, focalLength35mmEq) {
        case let (mm?, eq?) where mm > 0 && eq > 0:
            let base = Self.formatFocalMillimeters(mm)
            if abs(Double(eq) - mm) > 2.0 {
                return "\(base) мм (экв. \(eq) мм)"
            }
            return "\(base) мм"
        case let (mm?, _) where mm > 0:
            return "\(Self.formatFocalMillimeters(mm)) мм"
        case let (_, eq?) where eq > 0:
            return "экв. \(eq) мм"
        default:
            return nil
        }
    }

    public var compactExposureLine: String? {
        let parts = [formattedShutterSpeed, formattedAperture, formattedISO].compactMap { $0 }
        guard !parts.isEmpty else { return nil }
        return parts.joined(separator: " · ")
    }

    public var cameraDisplayName: String? {
        let make = cameraMake?.trimmingCharacters(in: .whitespacesAndNewlines)
        let model = cameraModel?.trimmingCharacters(in: .whitespacesAndNewlines)

        switch (make, model) {
        case let (m?, mod?) where !m.isEmpty && !mod.isEmpty:
            let firstMakeWord = m.split(separator: " ").first.map(String.init) ?? m
            if mod.lowercased().hasPrefix(firstMakeWord.lowercased()) {
                return mod
            }
            return "\(m) \(mod)"
        case let (_, mod?) where !mod.isEmpty:
            return mod
        case let (m?, _) where !m.isEmpty:
            return m
        default:
            return nil
        }
    }

    public var megapixelsText: String? {
        guard let w = pixelWidth, let h = pixelHeight, w > 0, h > 0 else { return nil }
        let mp = Double(w * h) / 1_000_000.0
        return String(format: "%.1f МП", mp)
    }

    public static func parseMaxApertureFromLensModel(_ lensModel: String) -> Double? {
        let pattern = #"(?:[fF]/?|1:)\s*(\d+(?:\.\d+)?)(?:\s*-\s*\d+(?:\.\d+)?)?"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(lensModel.startIndex..<lensModel.endIndex, in: lensModel)
        for match in regex.matches(in: lensModel, range: range) {
            guard match.numberOfRanges >= 2,
                  let captureRange = Range(match.range(at: 1), in: lensModel),
                  let value = Double(lensModel[captureRange]),
                  (0.7...32.0).contains(value) else {
                continue
            }
            return value
        }
        return nil
    }

    private static func formatFNumber(_ value: Double?) -> String? {
        guard let value, value > 0, value.isFinite else { return nil }
        if abs(value - value.rounded()) < 0.05 {
            return "f/\(Int(value.rounded()))"
        }
        return String(format: "f/%.1f", value)
    }

    private static func formatFocalMillimeters(_ mm: Double) -> String {
        if abs(mm - mm.rounded()) < 0.05 {
            return "\(Int(mm.rounded()))"
        }
        return String(format: "%.1f", mm)
    }
}
