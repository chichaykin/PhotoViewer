import Foundation

public enum CropAspectPreset: String, CaseIterable, Sendable, Codable, Hashable {
    case free
    case original
    case ratio3x2
    case ratio4x3
    case ratio1x1
    case ratio16x9
    case ratio4x5

    /// Landscape width/height ratio (nil for `.free` and `.original`).
    public var numericRatio: Double? {
        switch self {
        case .free, .original:
            return nil
        case .ratio3x2:
            return 3.0 / 2.0
        case .ratio4x3:
            return 4.0 / 3.0
        case .ratio1x1:
            return 1.0
        case .ratio16x9:
            return 16.0 / 9.0
        case .ratio4x5:
            return 4.0 / 5.0
        }
    }

    public func localizedName(in language: ResolvedLanguage) -> String {
        switch self {
        case .free:
            return language == .russian ? "Свободно" : "Free"
        case .original:
            return language == .russian ? "Оригинал" : "Original"
        case .ratio3x2:
            return "3:2"
        case .ratio4x3:
            return "4:3"
        case .ratio1x1:
            return "1:1"
        case .ratio16x9:
            return "16:9"
        case .ratio4x5:
            return "4:5"
        }
    }

    public var isSquare: Bool {
        self == .ratio1x1
    }
}

public enum CropHandle: Sendable, Hashable {
    case topLeft
    case topRight
    case bottomLeft
    case bottomRight
    case top
    case bottom
    case left
    case right
    case body
}

public struct PhotoEditParams: Sendable, Codable, Hashable {
    public static let fullFrameCrop = NormalizedRect(x: 0, y: 0, width: 1, height: 1)
    public static let maxStraightenDegrees: Double = 45.0
    public static let identity = PhotoEditParams()

    /// Clockwise 90-degree rotations (`0...3`).
    public var quarterTurnsClockwise: Int {
        didSet {
            quarterTurnsClockwise = ((quarterTurnsClockwise % 4) + 4) % 4
        }
    }
    public var flipHorizontal: Bool
    public var flipVertical: Bool
    /// Clockwise straighten angle in degrees (`-45...45`).
    public var straightenDegrees: Double {
        didSet {
            straightenDegrees = Self.clampAngle(straightenDegrees)
        }
    }
    /// Normalized crop rectangle in top-left origin coordinates (`0...1`) inside the oriented & straightened frame.
    public var cropRect: NormalizedRect
    public var aspectPreset: CropAspectPreset

    public init(
        quarterTurnsClockwise: Int = 0,
        flipHorizontal: Bool = false,
        flipVertical: Bool = false,
        straightenDegrees: Double = 0,
        cropRect: NormalizedRect = .init(x: 0, y: 0, width: 1, height: 1),
        aspectPreset: CropAspectPreset = .free
    ) {
        self.quarterTurnsClockwise = ((quarterTurnsClockwise % 4) + 4) % 4
        self.flipHorizontal = flipHorizontal
        self.flipVertical = flipVertical
        self.straightenDegrees = Self.clampAngle(straightenDegrees)
        self.cropRect = cropRect
        self.aspectPreset = aspectPreset
    }

    public var hasCrop: Bool {
        abs(cropRect.x) > 0.001
            || abs(cropRect.y) > 0.001
            || abs(cropRect.width - 1.0) > 0.001
            || abs(cropRect.height - 1.0) > 0.001
    }

    public var hasStraighten: Bool {
        abs(straightenDegrees) > 0.01
    }

    public var hasRotationOrFlip: Bool {
        quarterTurnsClockwise != 0 || flipHorizontal || flipVertical
    }

    public var isIdentity: Bool {
        !hasRotationOrFlip && !hasStraighten && !hasCrop
    }

    public mutating func rotateClockwise() {
        quarterTurnsClockwise = (quarterTurnsClockwise + 1) % 4
    }

    public mutating func rotateCounterClockwise() {
        quarterTurnsClockwise = (quarterTurnsClockwise + 3) % 4
    }

    public static func clampAngle(_ degrees: Double) -> Double {
        guard degrees.isFinite else { return 0 }
        return min(maxStraightenDegrees, max(-maxStraightenDegrees, degrees))
    }
}

public struct FolderEditState: Sendable, Codable, Hashable {
    public let folderPath: String
    public var editsByAssetID: [String: PhotoEditParams]
    public var updatedAt: Date

    public init(
        folderPath: String,
        editsByAssetID: [String: PhotoEditParams] = [:],
        updatedAt: Date = Date()
    ) {
        self.folderPath = folderPath
        self.editsByAssetID = editsByAssetID
        self.updatedAt = updatedAt
    }

    public func edit(for assetID: String) -> PhotoEditParams? {
        guard let params = editsByAssetID[assetID], !params.isIdentity else {
            return nil
        }
        return params
    }

    public mutating func setEdit(_ params: PhotoEditParams?, for assetID: String) {
        if let params, !params.isIdentity {
            editsByAssetID[assetID] = params
        } else {
            editsByAssetID.removeValue(forKey: assetID)
        }
        updatedAt = Date()
    }

    public mutating func removeAssets(_ assetIDs: [String]) {
        for id in assetIDs {
            editsByAssetID.removeValue(forKey: id)
        }
        updatedAt = Date()
    }
}

public enum EditGeometryMath {
    /// Returns image dimensions after applying clockwise 90° quarter turns.
    public static func orientedDimensions(
        width: Double,
        height: Double,
        quarterTurnsClockwise: Int
    ) -> (width: Double, height: Double) {
        let turns = ((quarterTurnsClockwise % 4) + 4) % 4
        if turns % 2 == 1 {
            return (width: height, height: width)
        }
        return (width: width, height: height)
    }

    /// Computes the minimum uniform zoom factor needed so a rotated `width × height` image
    /// completely covers an unrotated `width × height` frame without black corners.
    public static func inscribeFillScale(
        width: Double,
        height: Double,
        angleDegrees: Double
    ) -> Double {
        guard width > 0, height > 0, angleDegrees.isFinite else { return 1.0 }
        let radians = abs(angleDegrees) * .pi / 180.0
        guard radians > 1e-6 else { return 1.0 }
        let cosA = abs(cos(radians))
        let sinA = abs(sin(radians))
        let scaleW = cosA + (height / width) * sinA
        let scaleH = cosA + (width / height) * sinA
        return max(1.0, max(scaleW, scaleH))
    }

    /// Computes the pixel aspect ratio (`width / height`) for a preset on an oriented image.
    public static func targetPixelAspect(
        for preset: CropAspectPreset,
        orientedWidth: Double,
        orientedHeight: Double,
        matchPortraitOrientation: Bool? = nil
    ) -> Double? {
        guard orientedWidth > 0, orientedHeight > 0 else { return nil }
        switch preset {
        case .free:
            return nil
        case .original:
            return orientedWidth / orientedHeight
        case .ratio1x1:
            return 1.0
        default:
            guard let base = preset.numericRatio else { return nil }
            let major = max(base, 1.0 / base)
            let minor = min(base, 1.0 / base)
            let usePortrait = matchPortraitOrientation ?? (orientedHeight > orientedWidth)
            return usePortrait ? (minor / major) : (major / minor)
        }
    }

    /// Returns the largest centered normalized crop rect matching `targetPixelAspect` (width / height in pixels).
    public static func centeredCropRect(
        orientedWidth: Double,
        orientedHeight: Double,
        targetPixelAspect: Double
    ) -> NormalizedRect {
        guard orientedWidth > 0, orientedHeight > 0, targetPixelAspect > 0, targetPixelAspect.isFinite else {
            return PhotoEditParams.fullFrameCrop
        }
        let imageAspect = orientedWidth / orientedHeight
        if targetPixelAspect >= imageAspect {
            // Width fills frame; shrink height.
            let normHeight = min(1.0, max(0.0, imageAspect / targetPixelAspect))
            let y = (1.0 - normHeight) / 2.0
            return NormalizedRect(x: 0, y: y, width: 1.0, height: normHeight)
        } else {
            // Height fills frame; shrink width.
            let normWidth = min(1.0, max(0.0, targetPixelAspect / imageAspect))
            let x = (1.0 - normWidth) / 2.0
            return NormalizedRect(x: x, y: 0, width: normWidth, height: 1.0)
        }
    }

    /// Swaps the current crop rectangle's pixel aspect ratio (`w:h` -> `h:w`) around its center.
    public static func swapCropOrientation(
        cropRect: NormalizedRect,
        orientedWidth: Double,
        orientedHeight: Double
    ) -> NormalizedRect {
        guard orientedWidth > 0, orientedHeight > 0, cropRect.width > 0, cropRect.height > 0 else {
            return cropRect
        }
        let pxW = cropRect.width * orientedWidth
        let pxH = cropRect.height * orientedHeight
        let targetAspect = pxH / pxW
        let currentArea = pxW * pxH

        var newPxW = sqrt(currentArea * targetAspect)
        var newPxH = newPxW / targetAspect

        if newPxW > orientedWidth {
            let s = orientedWidth / newPxW
            newPxW *= s
            newPxH *= s
        }
        if newPxH > orientedHeight {
            let s = orientedHeight / newPxH
            newPxW *= s
            newPxH *= s
        }

        let normW = min(1.0, newPxW / orientedWidth)
        let normH = min(1.0, newPxH / orientedHeight)
        let x = min(1.0 - normW, max(0.0, cropRect.centerX - normW / 2.0))
        let y = min(1.0 - normH, max(0.0, cropRect.centerY - normH / 2.0))
        return NormalizedRect(x: x, y: y, width: normW, height: normH)
    }

    /// Computes a new normalized crop rectangle while dragging a handle or the crop body.
    public static func resizedCropRect(
        initial: NormalizedRect,
        handle: CropHandle,
        deltaX: Double,
        deltaY: Double,
        orientedWidth: Double = 1.0,
        orientedHeight: Double = 1.0,
        lockedPixelAspect: Double? = nil,
        minEdge: Double = 0.08
    ) -> NormalizedRect {
        let safeW = max(1e-6, orientedWidth)
        let safeH = max(1e-6, orientedHeight)
        let clampedMinEdge = min(0.95, max(0.01, minEdge))

        if handle == .body {
            let newX = min(1.0 - initial.width, max(0.0, initial.x + deltaX))
            let newY = min(1.0 - initial.height, max(0.0, initial.y + deltaY))
            return NormalizedRect(x: newX, y: newY, width: initial.width, height: initial.height)
        }

        guard let lockedAspect = lockedPixelAspect, lockedAspect > 0, lockedAspect.isFinite else {
            return resizedFreeCropRect(
                initial: initial,
                handle: handle,
                deltaX: deltaX,
                deltaY: deltaY,
                minEdge: clampedMinEdge
            )
        }

        return resizedLockedCropRect(
            initial: initial,
            handle: handle,
            deltaX: deltaX,
            deltaY: deltaY,
            orientedWidth: safeW,
            orientedHeight: safeH,
            aspect: lockedAspect,
            minEdge: clampedMinEdge
        )
    }

    private static func resizedFreeCropRect(
        initial: NormalizedRect,
        handle: CropHandle,
        deltaX: Double,
        deltaY: Double,
        minEdge: Double
    ) -> NormalizedRect {
        var left = initial.x
        var right = initial.x + initial.width
        var top = initial.y
        var bottom = initial.y + initial.height

        switch handle {
        case .topLeft:
            left = min(max(0.0, left + deltaX), right - minEdge)
            top = min(max(0.0, top + deltaY), bottom - minEdge)
        case .topRight:
            right = max(min(1.0, right + deltaX), left + minEdge)
            top = min(max(0.0, top + deltaY), bottom - minEdge)
        case .bottomLeft:
            left = min(max(0.0, left + deltaX), right - minEdge)
            bottom = max(min(1.0, bottom + deltaY), top + minEdge)
        case .bottomRight:
            right = max(min(1.0, right + deltaX), left + minEdge)
            bottom = max(min(1.0, bottom + deltaY), top + minEdge)
        case .top:
            top = min(max(0.0, top + deltaY), bottom - minEdge)
        case .bottom:
            bottom = max(min(1.0, bottom + deltaY), top + minEdge)
        case .left:
            left = min(max(0.0, left + deltaX), right - minEdge)
        case .right:
            right = max(min(1.0, right + deltaX), left + minEdge)
        case .body:
            break
        }

        return NormalizedRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    private static func resizedLockedCropRect(
        initial: NormalizedRect,
        handle: CropHandle,
        deltaX: Double,
        deltaY: Double,
        orientedWidth W: Double,
        orientedHeight H: Double,
        aspect: Double,
        minEdge: Double
    ) -> NormalizedRect {
        let initLeft = initial.x * W
        let initRight = (initial.x + initial.width) * W
        let initTop = initial.y * H
        let initBottom = (initial.y + initial.height) * H
        let initCX = (initLeft + initRight) / 2.0
        let initCY = (initTop + initBottom) / 2.0
        let dx = deltaX * W
        let dy = deltaY * H

        // Minimum pixel width/height ensuring both normalized edges stay >= minEdge.
        let minPxW = max(minEdge * W, minEdge * H * aspect)
        let minPxH = minPxW / aspect

        var left = initLeft
        var right = initRight
        var top = initTop
        var bottom = initBottom

        func applyCorner(anchorX: Double, anchorY: Double, movingX: Double, movingY: Double, signX: Double, signY: Double) {
            let maxW = signX < 0 ? anchorX : (W - anchorX)
            let maxH = signY < 0 ? anchorY : (H - anchorY)
            let maxAllowedW = max(minPxW, min(maxW, maxH * aspect))

            let rawW = max(0.0, (movingX - anchorX) * signX)
            let rawH = max(0.0, (movingY - anchorY) * signY)
            let desiredW: Double
            if abs(dx / W) >= abs(dy / H) {
                desiredW = rawW
            } else {
                desiredW = rawH * aspect
            }
            let clampedW = min(maxAllowedW, max(minPxW, desiredW))
            let clampedH = clampedW / aspect

            if signX < 0 {
                left = anchorX - clampedW
                right = anchorX
            } else {
                left = anchorX
                right = anchorX + clampedW
            }
            if signY < 0 {
                top = anchorY - clampedH
                bottom = anchorY
            } else {
                top = anchorY
                bottom = anchorY + clampedH
            }
        }

        switch handle {
        case .topLeft:
            applyCorner(anchorX: initRight, anchorY: initBottom, movingX: initLeft + dx, movingY: initTop + dy, signX: -1, signY: -1)
        case .topRight:
            applyCorner(anchorX: initLeft, anchorY: initBottom, movingX: initRight + dx, movingY: initTop + dy, signX: 1, signY: -1)
        case .bottomLeft:
            applyCorner(anchorX: initRight, anchorY: initTop, movingX: initLeft + dx, movingY: initBottom + dy, signX: -1, signY: 1)
        case .bottomRight:
            applyCorner(anchorX: initLeft, anchorY: initTop, movingX: initRight + dx, movingY: initBottom + dy, signX: 1, signY: 1)
        case .top:
            let maxHFromAnchor = initBottom
            let maxHFromSides = min(initCX, W - initCX) * 2.0 / aspect
            let maxH = max(minPxH, min(maxHFromAnchor, maxHFromSides))
            let newH = min(maxH, max(minPxH, initBottom - (initTop + dy)))
            let newW = newH * aspect
            top = initBottom - newH
            bottom = initBottom
            left = initCX - newW / 2.0
            right = initCX + newW / 2.0
        case .bottom:
            let maxHFromAnchor = H - initTop
            let maxHFromSides = min(initCX, W - initCX) * 2.0 / aspect
            let maxH = max(minPxH, min(maxHFromAnchor, maxHFromSides))
            let newH = min(maxH, max(minPxH, (initBottom + dy) - initTop))
            let newW = newH * aspect
            top = initTop
            bottom = initTop + newH
            left = initCX - newW / 2.0
            right = initCX + newW / 2.0
        case .left:
            let maxWFromAnchor = initRight
            let maxWFromSides = min(initCY, H - initCY) * 2.0 * aspect
            let maxW = max(minPxW, min(maxWFromAnchor, maxWFromSides))
            let newW = min(maxW, max(minPxW, initRight - (initLeft + dx)))
            let newH = newW / aspect
            left = initRight - newW
            right = initRight
            top = initCY - newH / 2.0
            bottom = initCY + newH / 2.0
        case .right:
            let maxWFromAnchor = W - initLeft
            let maxWFromSides = min(initCY, H - initCY) * 2.0 * aspect
            let maxW = max(minPxW, min(maxWFromAnchor, maxWFromSides))
            let newW = min(maxW, max(minPxW, (initRight + dx) - initLeft))
            let newH = newW / aspect
            left = initLeft
            right = initLeft + newW
            top = initCY - newH / 2.0
            bottom = initCY + newH / 2.0
        case .body:
            break
        }

        // Guard against tiny floating-point overshoot outside [0, W] x [0, H].
        left = min(W, max(0.0, left))
        right = min(W, max(left, right))
        top = min(H, max(0.0, top))
        bottom = min(H, max(top, bottom))

        return NormalizedRect(
            x: left / W,
            y: top / H,
            width: (right - left) / W,
            height: (bottom - top) / H
        )
    }
}
