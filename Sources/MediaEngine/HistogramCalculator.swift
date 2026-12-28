import CoreGraphics
import Foundation
import PhotoCoachCore

public struct HistogramAnalysisResult: @unchecked Sendable {
    public let histogram: HistogramData
    public let clippingOverlay: CGImage?

    public init(histogram: HistogramData, clippingOverlay: CGImage?) {
        self.histogram = histogram
        self.clippingOverlay = clippingOverlay
    }
}

public enum HistogramCalculator {
    public static func calculate(
        from cgImage: CGImage,
        highlightThreshold: Int = 252,
        shadowThreshold: Int = 3,
        maxAnalysisDimension: Int = 1024,
        generateClippingOverlay: Bool = true
    ) -> HistogramAnalysisResult? {
        let sourceWidth = cgImage.width
        let sourceHeight = cgImage.height
        guard sourceWidth > 0, sourceHeight > 0 else { return nil }

        let maxDim = max(sourceWidth, sourceHeight)
        let targetScale = maxDim > maxAnalysisDimension ? Double(maxAnalysisDimension) / Double(maxDim) : 1.0
        let width = max(1, Int((Double(sourceWidth) * targetScale).rounded()))
        let height = max(1, Int((Double(sourceHeight) * targetScale).rounded()))
        let bytesPerRow = width * 4
        let byteCount = bytesPerRow * height

        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }

        var pixels = [UInt8](repeating: 0, count: byteCount)
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

        let rendered: Bool = pixels.withUnsafeMutableBytes { buffer in
            guard let baseAddress = buffer.baseAddress,
                  let context = CGContext(
                      data: baseAddress,
                      width: width,
                      height: height,
                      bitsPerComponent: 8,
                      bytesPerRow: bytesPerRow,
                      space: colorSpace,
                      bitmapInfo: bitmapInfo
                  ) else {
                return false
            }
            context.interpolationQuality = .low
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard rendered else { return nil }

        var redBins = [Int](repeating: 0, count: 256)
        var greenBins = [Int](repeating: 0, count: 256)
        var blueBins = [Int](repeating: 0, count: 256)
        var lumaBins = [Int](repeating: 0, count: 256)

        var highlightClipped = 0
        var shadowClipped = 0
        let totalPixels = width * height

        var overlayBytes = generateClippingOverlay ? [UInt8](repeating: 0, count: byteCount) : []

        let hi = UInt8(min(255, max(0, highlightThreshold)))
        let lo = UInt8(min(255, max(0, shadowThreshold)))

        pixels.withUnsafeBufferPointer { src in
            var idx = 0
            for y in 0..<height {
                for x in 0..<width {
                    let r = src[idx]
                    let g = src[idx + 1]
                    let b = src[idx + 2]

                    let ri = Int(r)
                    let gi = Int(g)
                    let bi = Int(b)

                    redBins[ri] += 1
                    greenBins[gi] += 1
                    blueBins[bi] += 1

                    let luma = (54 * ri + 183 * gi + 19 * bi) >> 8
                    lumaBins[min(255, max(0, luma))] += 1

                    let isHighlight = r >= hi || g >= hi || b >= hi
                    let isShadow = r <= lo && g <= lo && b <= lo

                    if isHighlight {
                        highlightClipped += 1
                        if generateClippingOverlay {
                            let isStripe = (((x + y) / 4) & 1) == 0
                            // Premultiplied RGBA values for CGImageAlphaInfo.premultipliedLast
                            if isStripe {
                                overlayBytes[idx] = 215
                                overlayBytes[idx + 1] = 42
                                overlayBytes[idx + 2] = 38
                                overlayBytes[idx + 3] = 215
                            } else {
                                overlayBytes[idx] = 115
                                overlayBytes[idx + 1] = 22
                                overlayBytes[idx + 2] = 20
                                overlayBytes[idx + 3] = 115
                            }
                        }
                    } else if isShadow {
                        shadowClipped += 1
                        if generateClippingOverlay {
                            let isStripe = (((x + y) / 4) & 1) == 0
                            // Premultiplied RGBA values for CGImageAlphaInfo.premultipliedLast
                            if isStripe {
                                overlayBytes[idx] = 38
                                overlayBytes[idx + 1] = 110
                                overlayBytes[idx + 2] = 215
                                overlayBytes[idx + 3] = 215
                            } else {
                                overlayBytes[idx] = 20
                                overlayBytes[idx + 1] = 58
                                overlayBytes[idx + 2] = 115
                                overlayBytes[idx + 3] = 115
                            }
                        }
                    }

                    idx += 4
                }
            }
        }

        let overlayImage: CGImage?
        if generateClippingOverlay && (highlightClipped > 0 || shadowClipped > 0) {
            let data = Data(overlayBytes) as CFData
            if let provider = CGDataProvider(data: data) {
                overlayImage = CGImage(
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bitsPerPixel: 32,
                    bytesPerRow: bytesPerRow,
                    space: colorSpace,
                    bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo),
                    provider: provider,
                    decode: nil,
                    shouldInterpolate: false,
                    intent: .defaultIntent
                )
            } else {
                overlayImage = nil
            }
        } else {
            overlayImage = nil
        }

        let histogram = HistogramData(
            red: redBins,
            green: greenBins,
            blue: blueBins,
            luminance: lumaBins,
            totalPixels: totalPixels,
            highlightClippedPixels: highlightClipped,
            shadowClippedPixels: shadowClipped,
            highlightThreshold: Int(hi),
            shadowThreshold: Int(lo)
        )

        return HistogramAnalysisResult(histogram: histogram, clippingOverlay: overlayImage)
    }
}
