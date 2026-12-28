import Foundation

public enum HistogramChannel: String, Sendable, CaseIterable, Hashable {
    case all
    case rgb
    case luminance

    public var localizedNameRU: String {
        switch self {
        case .all:
            return "Все"
        case .rgb:
            return "RGB"
        case .luminance:
            return "Яркость"
        }
    }
}

public struct HistogramData: Sendable, Codable, Hashable {
    public let red: [Int]
    public let green: [Int]
    public let blue: [Int]
    public let luminance: [Int]
    public let totalPixels: Int
    public let highlightClippedPixels: Int
    public let shadowClippedPixels: Int
    public let highlightThreshold: Int
    public let shadowThreshold: Int

    public init(
        red: [Int],
        green: [Int],
        blue: [Int],
        luminance: [Int],
        totalPixels: Int,
        highlightClippedPixels: Int,
        shadowClippedPixels: Int,
        highlightThreshold: Int = 252,
        shadowThreshold: Int = 3
    ) {
        self.red = red
        self.green = green
        self.blue = blue
        self.luminance = luminance
        self.totalPixels = totalPixels
        self.highlightClippedPixels = highlightClippedPixels
        self.shadowClippedPixels = shadowClippedPixels
        self.highlightThreshold = highlightThreshold
        self.shadowThreshold = shadowThreshold
    }

    public var highlightClippingPercent: Double {
        guard totalPixels > 0 else { return 0 }
        return (Double(highlightClippedPixels) / Double(totalPixels)) * 100.0
    }

    public var shadowClippingPercent: Double {
        guard totalPixels > 0 else { return 0 }
        return (Double(shadowClippedPixels) / Double(totalPixels)) * 100.0
    }

    public var meanLuminance: Double {
        guard totalPixels > 0, luminance.count == 256 else { return 0 }
        var sum = 0
        for bin in 0..<256 {
            sum += bin * luminance[bin]
        }
        return Double(sum) / (Double(totalPixels) * 255.0)
    }

    /// Difference between 99th and 1st luminance percentiles normalized to `0...1`.
    public var dynamicRangeSpread: Double {
        guard totalPixels > 0, luminance.count == 256 else { return 0 }
        let lowTarget = Double(totalPixels) * 0.01
        let highTarget = Double(totalPixels) * 0.99
        var cumulative = 0
        var lowBin = 0
        var highBin = 255
        var foundLow = false

        for bin in 0..<256 {
            cumulative += luminance[bin]
            if !foundLow && Double(cumulative) >= lowTarget {
                lowBin = bin
                foundLow = true
            }
            if Double(cumulative) >= highTarget {
                highBin = bin
                break
            }
        }
        return Double(max(0, highBin - lowBin)) / 255.0
    }

    /// Normalizes 256 histogram bins into `0...1` using interior bins `1...254` as scale ceiling
    /// (falling back to full `0...255` max when interior bins are all zero) so border/clipping spikes
    /// do not flatten the rest of the tonal curve.
    public func normalizedBins(_ bins: [Int]) -> [Double] {
        guard !bins.isEmpty else { return [] }
        let interiorMax: Int
        if bins.count >= 256 {
            interiorMax = bins[1...254].max() ?? 0
        } else {
            interiorMax = bins.max() ?? 0
        }
        let scaleCeiling = interiorMax > 0 ? interiorMax : (bins.max() ?? 0)
        guard scaleCeiling > 0 else {
            return Array(repeating: 0, count: bins.count)
        }
        let divisor = Double(scaleCeiling)
        return bins.map { min(1.0, max(0.0, Double($0) / divisor)) }
    }
}
