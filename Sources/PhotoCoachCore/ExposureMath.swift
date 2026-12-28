import Foundation

public struct ExposureSetting: Sendable, Codable, Hashable {
    public let shutterSeconds: Double
    public let fNumber: Double
    public let iso: Int

    public init(shutterSeconds: Double, fNumber: Double, iso: Int) {
        self.shutterSeconds = shutterSeconds
        self.fNumber = fNumber
        self.iso = iso
    }

    public var formattedShutter: String {
        PhotoMetadata(exposureTimeSeconds: shutterSeconds).formattedShutterSpeed ?? "—"
    }

    public var formattedAperture: String {
        PhotoMetadata(fNumber: fNumber).formattedAperture ?? "—"
    }

    public var formattedISO: String {
        "ISO \(iso)"
    }

    public var formattedSummary: String {
        "\(formattedShutter) · \(formattedAperture) · \(formattedISO)"
    }
}

public enum ExposureMath {
    /// Standard 1/3-stop shutter speeds ordered from slowest (30 s) to fastest (1/8000 s).
    public static let standardShutterSpeeds: [Double] = [
        30.0, 25.0, 20.0, 15.0, 13.0, 10.0, 8.0, 6.0, 5.0, 4.0, 3.2, 2.5, 2.0, 1.6, 1.3, 1.0,
        0.8, 0.6, 0.5, 0.4, 1.0 / 3.0, 0.25, 0.2, 1.0 / 6.0, 0.125, 0.1,
        1.0 / 13.0, 1.0 / 15.0, 0.05, 0.04, 1.0 / 30.0, 0.025, 0.02, 1.0 / 60.0,
        0.0125, 0.01, 0.008, 1.0 / 160.0, 0.005, 0.004, 1.0 / 320.0, 0.0025, 0.002,
        1.0 / 640.0, 0.00125, 0.001, 0.0008, 1.0 / 1600.0, 0.0005, 0.0004, 1.0 / 3200.0,
        0.00025, 0.0002, 1.0 / 6400.0, 0.000125
    ]

    public static let standardApertures: [Double] = [
        1.2, 1.4, 1.6, 1.8, 2.0, 2.2, 2.5, 2.8, 3.2, 3.5, 4.0, 4.5, 5.0, 5.6,
        6.3, 7.1, 8.0, 9.0, 10.0, 11.0, 13.0, 14.0, 16.0, 18.0, 20.0, 22.0
    ]

    public static let standardISOs: [Int] = [
        100, 125, 160, 200, 250, 320, 400, 500, 640, 800, 1000, 1250, 1600,
        2000, 2500, 3200, 4000, 5000, 6400, 8000, 10000, 12800, 16000, 20000, 25600
    ]

    /// Relative sensor exposure brightness in stops (`log2((t * ISO / 100) / N^2)`).
    /// Two settings with equal `relativeEV` produce the same image brightness.
    public static func relativeEV(shutter: Double, fNumber: Double, iso: Int) -> Double {
        let safeShutter = max(1e-6, shutter)
        let safeF = max(0.5, fNumber)
        let safeISO = max(1.0, Double(iso))
        return log2((safeShutter * safeISO / 100.0) / (safeF * safeF))
    }

    /// Picks the slowest standard shutter speed that is at least as fast as `maxSeconds`.
    public static func snapShutterAtLeastAsFastAs(_ maxSeconds: Double) -> Double {
        let toleranceLimit = maxSeconds * 1.03
        return standardShutterSpeeds.first(where: { $0 <= toleranceLimit }) ?? (1.0 / 8000.0)
    }

    public static func snapShutterClosest(to seconds: Double) -> Double {
        let clamped = max(1.0 / 8000.0, min(30.0, seconds))
        let targetLog = log2(clamped)
        return standardShutterSpeeds.min { abs(log2($0) - targetLog) < abs(log2($1) - targetLog) } ?? clamped
    }

    public static func snapApertureClosest(
        to fNumber: Double,
        minFNumber: Double? = nil,
        maxFNumber: Double? = nil
    ) -> Double {
        let candidates = standardApertures.filter { value in
            if let minF = minFNumber, value < minF - 0.01 { return false }
            if let maxF = maxFNumber, value > maxF + 0.01 { return false }
            return true
        }
        let pool = candidates.isEmpty ? standardApertures : candidates
        let targetLog = log2(max(0.7, fNumber))
        return pool.min { abs(log2($0) - targetLog) < abs(log2($1) - targetLog) } ?? fNumber
    }

    public static func snapISOClosest(to rawISO: Double) -> Int {
        let clamped = max(100.0, min(25600.0, rawISO))
        let targetLog = log2(clamped)
        return standardISOs.min { abs(log2(Double($0)) - targetLog) < abs(log2(Double($1)) - targetLog) } ?? Int(clamped.rounded())
    }

    /// Suggests an exposure-equivalent faster shutter setting, opening aperture first when lens allows,
    /// then raising ISO for the remaining stops.
    public static func suggestFasterShutter(
        currentShutter: Double,
        currentFNumber: Double,
        currentISO: Int,
        targetMaxShutter: Double,
        lensMaxAperture: Double?,
        minimumPracticalAperture: Double = 2.0
    ) -> ExposureSetting {
        let newShutter = snapShutterAtLeastAsFastAs(targetMaxShutter)
        let neededStops = max(0.0, log2(currentShutter / newShutter))

        let newF: Double
        if let lensMin = lensMaxAperture,
           currentFNumber > max(lensMin, minimumPracticalAperture) + 0.15 {
            let minAllowedF = max(lensMin, minimumPracticalAperture)
            let maxApertureGainStops = max(0.0, 2.0 * log2(currentFNumber / minAllowedF))
            let apertureStopsToUse = min(neededStops, maxApertureGainStops)
            let idealF = currentFNumber / pow(2.0, apertureStopsToUse / 2.0)
            newF = snapApertureClosest(to: idealF, minFNumber: minAllowedF, maxFNumber: currentFNumber)
        } else {
            newF = currentFNumber
        }

        let gainedFromAperture = 2.0 * log2(currentFNumber / max(0.5, newF))
        let remainingISOStops = max(0.0, neededStops - gainedFromAperture)
        let rawISO = Double(currentISO) * pow(2.0, remainingISOStops)
        let newISO = snapISOClosest(to: rawISO)

        return ExposureSetting(shutterSeconds: newShutter, fNumber: newF, iso: newISO)
    }

    /// Suggests an exposure-equivalent lower-ISO setting by lengthening shutter up to `safeMaxShutter`
    /// and optionally widening a stopped-down aperture (`> f/8`).
    public static func suggestLowerISO(
        currentShutter: Double,
        currentFNumber: Double,
        currentISO: Int,
        safeMaxShutter: Double,
        lensMaxAperture: Double?,
        allowOpeningStoppedDownAperture: Bool
    ) -> ExposureSetting? {
        let safeShutter = snapShutterAtLeastAsFastAs(safeMaxShutter)
        let newShutter = currentShutter < safeShutter * 0.85 ? max(currentShutter, safeShutter) : currentShutter

        let newF: Double
        if allowOpeningStoppedDownAperture && currentFNumber > 8.0 {
            let minSafeF = max(lensMaxAperture ?? 5.6, 5.6)
            newF = snapApertureClosest(to: minSafeF, minFNumber: minSafeF, maxFNumber: currentFNumber)
        } else {
            newF = currentFNumber
        }

        let shutterGain = max(0.0, log2(newShutter / max(1e-6, currentShutter)))
        let apertureGain = max(0.0, 2.0 * log2(currentFNumber / max(0.5, newF)))
        let totalGain = shutterGain + apertureGain

        guard totalGain >= 0.55 else { return nil }

        let rawISO = max(100.0, Double(currentISO) / pow(2.0, totalGain))
        let newISO = snapISOClosest(to: rawISO)
        guard newISO < currentISO else { return nil }

        return ExposureSetting(shutterSeconds: newShutter, fNumber: newF, iso: newISO)
    }
}
