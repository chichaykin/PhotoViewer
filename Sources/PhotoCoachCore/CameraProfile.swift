import Foundation

public enum SceneGenre: String, Sendable, Codable, CaseIterable, Hashable {
    case auto
    case staticScene
    case portrait
    case motion

    public var localizedNameRU: String {
        switch self {
        case .auto:
            return "Авто"
        case .staticScene:
            return "Статика"
        case .portrait:
            return "Портрет"
        case .motion:
            return "Движение"
        }
    }

    public var shortDescriptionRU: String {
        switch self {
        case .auto:
            return "Автоопределение сюжета по EXIF (базовый порог с рук 1/60 с или 1/30 с со стабом)"
        case .staticScene:
            return "Пейзаж, архитектура, предметка: учитывается полный эффект стабилизатора"
        case .portrait:
            return "Люди и портреты: выдержка не длиннее 1/100 с, чтобы избежать микродвижений"
        case .motion:
            return "Дети, спорт, улица: выдержка не длиннее 1/320 с (стабилизатор не замораживает объект)"
        }
    }
}

public enum SensorCropPreset: String, Sendable, Codable, CaseIterable, Hashable {
    case auto
    case fullFrame
    case apsC
    case apsCCanon
    case microFourThirds
    case oneInch

    public var localizedNameRU: String {
        switch self {
        case .auto:
            return "Авто (из EXIF)"
        case .fullFrame:
            return "Full Frame (1.0×)"
        case .apsC:
            return "APS-C (1.5×)"
        case .apsCCanon:
            return "APS-C Canon (1.6×)"
        case .microFourThirds:
            return "Micro 4/3 (2.0×)"
        case .oneInch:
            return "1 дюйм (2.7×)"
        }
    }

    public var explicitCropFactor: Double? {
        switch self {
        case .auto:
            return nil
        case .fullFrame:
            return 1.0
        case .apsC:
            return 1.5
        case .apsCCanon:
            return 1.6
        case .microFourThirds:
            return 2.0
        case .oneInch:
            return 2.7
        }
    }
}

public struct CameraProfile: Sendable, Codable, Hashable {
    public static let supportedISOCeilings: [Int] = [400, 800, 1600, 3200, 6400, 12800]

    public var comfortableISOCeiling: Int
    public var hasStabilization: Bool
    public var stabilizationStops: Double
    public var fallbackCropPreset: SensorCropPreset

    public init(
        comfortableISOCeiling: Int = 1600,
        hasStabilization: Bool = false,
        stabilizationStops: Double = 2.5,
        fallbackCropPreset: SensorCropPreset = .auto
    ) {
        self.comfortableISOCeiling = comfortableISOCeiling
        self.hasStabilization = hasStabilization
        self.stabilizationStops = stabilizationStops
        self.fallbackCropPreset = fallbackCropPreset
    }

    public func effectiveFocalLength35mm(for metadata: PhotoMetadata) -> Double? {
        if let eq = metadata.focalLength35mmEq, eq > 0 {
            return Double(eq)
        }
        guard let mm = metadata.focalLengthMM, mm > 0 else {
            return nil
        }
        if let explicit = fallbackCropPreset.explicitCropFactor {
            return mm * explicit
        }
        let cropFactor = Self.inferCropFactor(make: metadata.cameraMake, model: metadata.cameraModel)
        return mm * cropFactor
    }

    private static func inferCropFactor(make: String?, model: String?) -> Double {
        let lowerMake = (make ?? "").lowercased()
        let lowerModel = (model ?? "").lowercased()

        // Check Micro 4/3 and Canon APS-C BEFORE Full Frame markers so "EOS R10"/"EOS R100"
        // never accidentally match "EOS R1".
        let mftModelMarkers = ["om-", "e-m", "dc-gh", "dc-g9", "dmc-g"]
        if lowerMake.contains("olympus")
            || lowerMake.contains("om digital")
            || mftModelMarkers.contains(where: { lowerModel.contains($0) }) {
            return 2.0
        }

        let canonApsCMarkers = ["eos r7", "eos r10", "eos r50", "eos r100", "eos m", "eos 90d", "eos 80d", "eos 7d", "rebel"]
        if lowerMake.contains("canon") && canonApsCMarkers.contains(where: { lowerModel.contains($0) }) {
            return 1.6
        }

        let fullFrameMarkers = [
            "ilce-7", "ilce-9", "ilce-1", "zv-e1",
            "eos r5", "eos r6", "eos r8", "eos r3", "eos r1", "eos rp", "eos 5d", "eos 6d", "eos-1d",
            "nikon z 5", "nikon z 6", "nikon z 7", "nikon z 8", "nikon z 9", "nikon z f",
            "z5", "z6", "z7", "z8", "z9",
            "d850", "d750", "d780", "d610",
            "dc-s5", "dc-s1", "dc-s9",
            "leica q", "leica m", "sl2", "sl3"
        ]
        if fullFrameMarkers.contains(where: { lowerModel.contains($0) }) {
            return 1.0
        }

        // Standard APS-C fallback (Sony, Fujifilm, Nikon DX, etc.)
        return 1.5
    }
}
