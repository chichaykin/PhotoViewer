import CoreGraphics
import Foundation
import PhotoCoachCore
import Vision

public enum VisionAnalyzer {
    private static let laplacianHalfSaturation = 160.0

    public static func analyze(
        cgImage: CGImage,
        maxAnalysisDimension: Int = 1024
    ) -> VisionAnalysisResult {
        let grayBuffer = makeGrayscaleBuffer(from: cgImage, maxAnalysisDimension: maxAnalysisDimension)

        var detectedFaces: [(rect: PhotoCoachCore.NormalizedRect, quality: Double?, yawDegrees: Double?, pitchDegrees: Double?)] = []
        var detectedSalient: [PhotoCoachCore.NormalizedRect] = []
        var detectedHumanBodies: [PhotoCoachCore.NormalizedRect] = []
        var horizonAngleDegrees: Double?
        var horizonConfidence: Double = 0

        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])

        // 1. Faces (prefer capture quality request, fallback to face rectangles)
        do {
            let qualityRequest = VNDetectFaceCaptureQualityRequest()
            try handler.perform([qualityRequest])
            let observations = qualityRequest.results ?? []
            for obs in observations {
                let rect = convertVisionBoundingBox(obs.boundingBox)
                guard rect.area >= 0.0025 else { continue }
                let quality = obs.faceCaptureQuality.map { Double($0) }
                let yawDeg = obs.yaw.map { $0.doubleValue * 180.0 / .pi }
                let pitchDeg = obs.pitch.map { $0.doubleValue * 180.0 / .pi }
                detectedFaces.append((rect: rect, quality: quality, yawDegrees: yawDeg, pitchDegrees: pitchDeg))
            }
        } catch {
            do {
                let faceRectRequest = VNDetectFaceRectanglesRequest()
                try handler.perform([faceRectRequest])
                let observations = faceRectRequest.results ?? []
                for obs in observations {
                    let rect = convertVisionBoundingBox(obs.boundingBox)
                    guard rect.area >= 0.0025 else { continue }
                    let yawDeg = obs.yaw.map { $0.doubleValue * 180.0 / .pi }
                    let pitchDeg = obs.pitch.map { $0.doubleValue * 180.0 / .pi }
                    detectedFaces.append((rect: rect, quality: nil, yawDegrees: yawDeg, pitchDegrees: pitchDeg))
                }
            } catch {
                // Keep empty if Vision face detection is unavailable.
            }
        }

        // 1b. Human bodies (for headroom / top-edge clip composition checks)
        do {
            let humanRequest = VNDetectHumanRectanglesRequest()
            humanRequest.upperBodyOnly = false
            try handler.perform([humanRequest])
            if let observations = humanRequest.results {
                for obs in observations {
                    let rect = convertVisionBoundingBox(obs.boundingBox)
                    guard rect.area >= 0.015 else { continue }
                    detectedHumanBodies.append(rect)
                }
            }
        } catch {
            // Optional check; ignore failures.
        }

        // 2. Salient objects (only when no faces detected)
        if detectedFaces.isEmpty {
            do {
                let saliencyRequest = VNGenerateAttentionBasedSaliencyImageRequest()
                try handler.perform([saliencyRequest])
                if let salientObjects = saliencyRequest.results?.first?.salientObjects {
                    for obj in salientObjects {
                        let rect = convertVisionBoundingBox(obj.boundingBox)
                        guard rect.area >= 0.01 else { continue }
                        detectedSalient.append(rect)
                    }
                }
            } catch {
                // Fallback center region applied below.
            }
        }

        // 3. Horizon tilt detection
        do {
            let horizonRequest = VNDetectHorizonRequest()
            try handler.perform([horizonRequest])
            if let observation = horizonRequest.results?.first {
                var deg = Double(observation.angle) * 180.0 / .pi
                while deg > 45.0 { deg -= 90.0 }
                while deg < -45.0 { deg += 90.0 }
                horizonAngleDegrees = deg
                horizonConfidence = Double(observation.confidence)
            }
        } catch {
            // Optional check; ignore failures.
        }

        // Build subject sharpness regions
        var subjects: [SubjectSharpnessRegion] = []
        if !detectedFaces.isEmpty {
            let sorted = detectedFaces.sorted { $0.rect.area > $1.rect.area }.prefix(6)
            for (index, item) in sorted.enumerated() {
                let sharpness: (variance: Double, score: Double) = grayBuffer.map { computeLaplacian(in: $0, region: item.rect) } ?? (variance: 0, score: 0)
                subjects.append(
                    SubjectSharpnessRegion(
                        id: "face-\(index)",
                        kind: .face,
                        boundingBox: item.rect,
                        laplacianVariance: sharpness.variance,
                        sharpnessScore: sharpness.score,
                        sharpnessLevel: SharpnessLevel.from(score: sharpness.score),
                        faceCaptureQuality: item.quality,
                        yawDegrees: item.yawDegrees,
                        pitchDegrees: item.pitchDegrees
                    )
                )
            }
        } else {
            let sorted = detectedSalient.sorted { $0.area > $1.area }.prefix(2)
            let boxes = sorted.isEmpty
                ? [PhotoCoachCore.NormalizedRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5)]
                : Array(sorted)
            for (index, rect) in boxes.enumerated() {
                let sharpness: (variance: Double, score: Double) = grayBuffer.map { computeLaplacian(in: $0, region: rect) } ?? (variance: 0, score: 0)
                subjects.append(
                    SubjectSharpnessRegion(
                        id: "salient-\(index)",
                        kind: .salientObject,
                        boundingBox: rect,
                        laplacianVariance: sharpness.variance,
                        sharpnessScore: sharpness.score,
                        sharpnessLevel: SharpnessLevel.from(score: sharpness.score),
                        faceCaptureQuality: nil
                    )
                )
            }
        }

        // Background sharpness outside primary subject (for bokeh detection)
        let backgroundScore: Double?
        if let gray = grayBuffer,
           let primary = subjects.first,
           primary.boundingBox.area < 0.75 {
            backgroundScore = computeBackgroundLaplacian(in: gray, excluding: primary.boundingBox).score
        } else {
            backgroundScore = nil
        }

        return VisionAnalysisResult(
            subjects: subjects,
            backgroundSharpnessScore: backgroundScore,
            horizonAngleDegrees: horizonAngleDegrees,
            horizonConfidence: horizonConfidence,
            humanBodyRects: detectedHumanBodies
        )
    }

    /// Computes resolution-normalized Laplacian variance and `0...1` sharpness score inside `region`.
    public static func computeSharpnessScore(
        in cgImage: CGImage,
        region: PhotoCoachCore.NormalizedRect = PhotoCoachCore.NormalizedRect(x: 0, y: 0, width: 1, height: 1),
        maxAnalysisDimension: Int = 1024
    ) -> (variance: Double, score: Double) {
        guard let gray = makeGrayscaleBuffer(from: cgImage, maxAnalysisDimension: maxAnalysisDimension) else {
            return (0, 0)
        }
        return computeLaplacian(in: gray, region: region)
    }

    private struct GrayscaleBuffer {
        let width: Int
        let height: Int
        let pixels: [UInt8]
    }

    private static func makeGrayscaleBuffer(
        from cgImage: CGImage,
        maxAnalysisDimension: Int
    ) -> GrayscaleBuffer? {
        let srcW = cgImage.width
        let srcH = cgImage.height
        guard srcW > 2, srcH > 2 else { return nil }

        let maxDim = max(srcW, srcH)
        let scale = maxDim > maxAnalysisDimension ? Double(maxAnalysisDimension) / Double(maxDim) : 1.0
        let width = max(3, Int((Double(srcW) * scale).rounded()))
        let height = max(3, Int((Double(srcH) * scale).rounded()))

        var pixels = [UInt8](repeating: 0, count: width * height)
        let colorSpace = CGColorSpaceCreateDeviceGray()
        let rendered: Bool = pixels.withUnsafeMutableBytes { buffer in
            guard let baseAddress = buffer.baseAddress,
                  let context = CGContext(
                      data: baseAddress,
                      width: width,
                      height: height,
                      bitsPerComponent: 8,
                      bytesPerRow: width,
                      space: colorSpace,
                      bitmapInfo: CGImageAlphaInfo.none.rawValue
                  ) else {
                return false
            }
            context.interpolationQuality = .medium
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard rendered else { return nil }
        return GrayscaleBuffer(width: width, height: height, pixels: pixels)
    }

    private static func computeLaplacian(
        in gray: GrayscaleBuffer,
        region: PhotoCoachCore.NormalizedRect
    ) -> (variance: Double, score: Double) {
        let w = gray.width
        let h = gray.height

        let minX = max(1, Int((region.x * Double(w)).rounded(.down)))
        let maxX = min(w - 2, Int(((region.x + region.width) * Double(w)).rounded(.up)))
        let minY = max(1, Int((region.y * Double(h)).rounded(.down)))
        let maxY = min(h - 2, Int(((region.y + region.height) * Double(h)).rounded(.up)))

        guard maxX >= minX, maxY >= minY else { return (0, 0) }

        var sum = 0.0
        var sumSq = 0.0
        var count = 0

        gray.pixels.withUnsafeBufferPointer { src in
            for y in minY...maxY {
                let rowOffset = y * w
                for x in minX...maxX {
                    let idx = rowOffset + x
                    let center = Int(src[idx])
                    let lap = Int(src[idx - 1]) + Int(src[idx + 1]) + Int(src[idx - w]) + Int(src[idx + w]) - 4 * center
                    let val = Double(lap)
                    sum += val
                    sumSq += val * val
                    count += 1
                }
            }
        }

        guard count > 0 else { return (0, 0) }
        let mean = sum / Double(count)
        let variance = max(0.0, (sumSq / Double(count)) - (mean * mean))
        let score = variance / (variance + laplacianHalfSaturation)
        return (variance, score)
    }

    private static func computeBackgroundLaplacian(
        in gray: GrayscaleBuffer,
        excluding region: PhotoCoachCore.NormalizedRect
    ) -> (variance: Double, score: Double) {
        let w = gray.width
        let h = gray.height

        let exMinX = Int((region.x * Double(w)).rounded(.down))
        let exMaxX = Int(((region.x + region.width) * Double(w)).rounded(.up))
        let exMinY = Int((region.y * Double(h)).rounded(.down))
        let exMaxY = Int(((region.y + region.height) * Double(h)).rounded(.up))

        var sum = 0.0
        var sumSq = 0.0
        var count = 0

        gray.pixels.withUnsafeBufferPointer { src in
            for y in 1..<(h - 1) {
                let inY = (y >= exMinY && y <= exMaxY)
                let rowOffset = y * w
                for x in 1..<(w - 1) {
                    if inY && x >= exMinX && x <= exMaxX {
                        continue
                    }
                    let idx = rowOffset + x
                    let center = Int(src[idx])
                    let lap = Int(src[idx - 1]) + Int(src[idx + 1]) + Int(src[idx - w]) + Int(src[idx + w]) - 4 * center
                    let val = Double(lap)
                    sum += val
                    sumSq += val * val
                    count += 1
                }
            }
        }

        guard count > 0 else { return (0, 0) }
        let mean = sum / Double(count)
        let variance = max(0.0, (sumSq / Double(count)) - (mean * mean))
        let score = variance / (variance + laplacianHalfSaturation)
        return (variance, score)
    }

    /// Converts Apple Vision bottom-left normalized coordinates into top-left `PhotoCoachCore.NormalizedRect`.
    private static func convertVisionBoundingBox(_ box: CGRect) -> PhotoCoachCore.NormalizedRect {
        PhotoCoachCore.NormalizedRect(
            x: Double(box.origin.x),
            y: Double(1.0 - box.origin.y - box.height),
            width: Double(box.width),
            height: Double(box.height)
        )
    }
}
