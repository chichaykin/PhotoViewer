import AppKit
import MediaEngine
import PhotoCoachCore
import SwiftUI

struct PhotoCanvasView: View {
    @Bindable var viewModel: ViewerViewModel

    @State private var gestureBaseScale: CGFloat?
    @State private var gestureBaseOffset: CGSize?

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black

                if viewModel.isEditing, let decoded = viewModel.currentDecoded {
                    editCanvasContent(decoded: decoded, viewport: geometry.size)
                } else if let displayImage = viewModel.displayedImage {
                    let fitSize = viewModel.fitSize

                    ZStack {
                        Image(decorative: displayImage, scale: 1.0, orientation: .up)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fit)

                        if viewModel.isZebraOverlayVisible,
                           !viewModel.isPeekingOriginal,
                           let zebraImage = viewModel.currentHistogramResult?.clippingOverlay {
                            Image(decorative: zebraImage, scale: 1.0, orientation: .up)
                                .resizable()
                                .interpolation(.none)
                                .aspectRatio(contentMode: .fit)
                                .allowsHitTesting(false)
                        }

                        if viewModel.isGridOverlayVisible {
                            RuleOfThirdsGridView(zoomScale: viewModel.zoomScale)
                                .allowsHitTesting(false)
                        }

                        if viewModel.isVisionOverlayVisible,
                           !viewModel.currentHasEdits,
                           let vision = viewModel.currentVisionResult {
                            VisionOverlayView(result: vision, zoomScale: viewModel.zoomScale)
                                .allowsHitTesting(false)
                        }

                        if viewModel.isPreviewingAICrop,
                           !viewModel.isPeekingOriginal,
                           let aiCrop = viewModel.currentAICritique?.suggestedCrop {
                            AISuggestedCropPreviewOverlay(crop: aiCrop, zoomScale: viewModel.zoomScale)
                                .allowsHitTesting(false)
                        }
                    }
                    .frame(width: fitSize.width, height: fitSize.height)
                    .scaleEffect(viewModel.zoomScale)
                    .offset(viewModel.panOffset)
                    .animation(.easeOut(duration: 0.18), value: gestureBaseScale == nil && gestureBaseOffset == nil ? viewModel.zoomScale : nil)
                }

                if viewModel.isLoadingImage && viewModel.currentDecoded == nil {
                    ProgressView()
                        .controlSize(.large)
                        .tint(.white.opacity(0.8))
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
            .contentShape(Rectangle())
            .onAppear {
                syncViewportMetrics(geometry.size)
            }
            .onChange(of: geometry.size) { _, newSize in
                syncViewportMetrics(newSize)
            }
            .gesture(
                SpatialTapGesture(count: 2)
                    .onEnded { value in
                        guard !viewModel.isEditing else { return }
                        withAnimation(.easeInOut(duration: 0.2)) {
                            viewModel.toggleFitAndActualSize(anchorInViewport: value.location)
                        }
                    },
                isEnabled: !viewModel.isEditing
            )
            .simultaneousGesture(
                MagnifyGesture()
                    .onChanged { value in
                        guard !viewModel.isEditing else { return }
                        let base = gestureBaseScale ?? viewModel.zoomScale
                        if gestureBaseScale == nil {
                            gestureBaseScale = base
                        }
                        let proposed = min(max(base * value.magnification, 1.0), viewModel.maxZoomScale)
                        viewModel.zoomScale = proposed
                        viewModel.panOffset = viewModel.clampedPanOffset(viewModel.panOffset, forScale: proposed)
                    }
                    .onEnded { _ in
                        guard !viewModel.isEditing else { return }
                        if viewModel.zoomScale <= 1.03 {
                            withAnimation(.easeOut(duration: 0.18)) {
                                viewModel.resetZoom()
                            }
                        }
                        gestureBaseScale = nil
                    },
                isEnabled: !viewModel.isEditing
            )
            .simultaneousGesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { value in
                        guard !viewModel.isEditing, viewModel.isZoomed else { return }
                        let base = gestureBaseOffset ?? viewModel.panOffset
                        if gestureBaseOffset == nil {
                            gestureBaseOffset = base
                        }
                        let proposed = CGSize(
                            width: base.width + value.translation.width,
                            height: base.height + value.translation.height
                        )
                        viewModel.panOffset = viewModel.clampedPanOffset(proposed, forScale: viewModel.zoomScale)
                    }
                    .onEnded { _ in
                        gestureBaseOffset = nil
                    },
                isEnabled: !viewModel.isEditing
            )
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private func editCanvasContent(decoded: DecodedImageResult, viewport: CGSize) -> some View {
        let draft = viewModel.draftEdit
        let topPad: CGFloat = 76
        let bottomPad: CGFloat = viewModel.isFilmstripVisible ? 132 : 30
        let leadingPad: CGFloat = 32
        let trailingPad: CGFloat = 362

        let availW = max(120, viewport.width - leadingPad - trailingPad)
        let availH = max(120, viewport.height - topPad - bottomPad)

        let oriented = EditGeometryMath.orientedDimensions(
            width: Double(decoded.image.width),
            height: Double(decoded.image.height),
            quarterTurnsClockwise: draft.quarterTurnsClockwise
        )
        let scale = min(availW / max(1, CGFloat(oriented.width)), availH / max(1, CGFloat(oriented.height)))
        let frameSize = CGSize(
            width: CGFloat(oriented.width) * scale,
            height: CGFloat(oriented.height) * scale
        )
        let isOddTurn = draft.quarterTurnsClockwise % 2 == 1
        let preRotW = isOddTurn ? frameSize.height : frameSize.width
        let preRotH = isOddTurn ? frameSize.width : frameSize.height
        let fillScale = EditGeometryMath.inscribeFillScale(
            width: oriented.width,
            height: oriented.height,
            angleDegrees: draft.straightenDegrees
        )

        ZStack {
            if viewModel.isPeekingOriginal {
                Image(decorative: decoded.image, scale: 1.0, orientation: .up)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: availW, maxHeight: availH)
            } else {
                ZStack {
                    Image(decorative: decoded.image, scale: 1.0, orientation: .up)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: preRotW, height: preRotH)
                        .rotationEffect(.degrees(Double(draft.quarterTurnsClockwise * 90)))
                        .scaleEffect(x: draft.flipHorizontal ? -1 : 1, y: draft.flipVertical ? -1 : 1)
                        .rotationEffect(.degrees(draft.straightenDegrees))
                        .scaleEffect(fillScale)
                        .frame(width: frameSize.width, height: frameSize.height)
                        .clipped()

                    CropStraightenOverlayView(
                        cropRect: $viewModel.draftEdit.cropRect,
                        orientedWidth: oriented.width,
                        orientedHeight: oriented.height,
                        lockedPixelAspect: viewModel.draftLockedPixelAspect(),
                        showFineStraightenGrid: viewModel.isDraggingStraighten
                    )
                    .frame(width: frameSize.width, height: frameSize.height)
                }
                .frame(width: frameSize.width, height: frameSize.height)
            }
        }
        .frame(width: availW, height: availH)
        .padding(.top, topPad)
        .padding(.bottom, bottomPad)
        .padding(.leading, leadingPad)
        .padding(.trailing, trailingPad)
    }

    private func syncViewportMetrics(_ size: CGSize) {
        viewModel.viewportSize = size
        viewModel.backingScaleFactor = NSApp.keyWindow?.backingScaleFactor
            ?? NSScreen.main?.backingScaleFactor
            ?? 2.0
        viewModel.panOffset = viewModel.clampedPanOffset(viewModel.panOffset, forScale: viewModel.zoomScale)
    }
}

private struct RuleOfThirdsGridView: View {
    let zoomScale: CGFloat

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            guard w > 4, h > 4 else { return }

            let invScale = 1.0 / max(1.0, zoomScale)
            let thirdX1 = w / 3.0
            let thirdX2 = (w * 2.0) / 3.0
            let thirdY1 = h / 3.0
            let thirdY2 = (h * 2.0) / 3.0

            var gridPath = Path()
            gridPath.move(to: CGPoint(x: thirdX1, y: 0))
            gridPath.addLine(to: CGPoint(x: thirdX1, y: h))
            gridPath.move(to: CGPoint(x: thirdX2, y: 0))
            gridPath.addLine(to: CGPoint(x: thirdX2, y: h))
            gridPath.move(to: CGPoint(x: 0, y: thirdY1))
            gridPath.addLine(to: CGPoint(x: w, y: thirdY1))
            gridPath.move(to: CGPoint(x: 0, y: thirdY2))
            gridPath.addLine(to: CGPoint(x: w, y: thirdY2))

            // Subtle center crosshair
            let cx = w / 2.0
            let cy = h / 2.0
            let arm = 8.0 * invScale
            gridPath.move(to: CGPoint(x: cx - arm, y: cy))
            gridPath.addLine(to: CGPoint(x: cx + arm, y: cy))
            gridPath.move(to: CGPoint(x: cx, y: cy - arm))
            gridPath.addLine(to: CGPoint(x: cx, y: cy + arm))

            // Dark backing stroke keeps grid readable on bright skies
            context.stroke(gridPath, with: .color(.black.opacity(0.45)), lineWidth: 2.0 * invScale)
            context.stroke(gridPath, with: .color(.white.opacity(0.75)), lineWidth: 1.0 * invScale)

            // Faint outer frame border
            let border = Path(CGRect(origin: .zero, size: size))
            context.stroke(border, with: .color(.white.opacity(0.35)), lineWidth: 1.0 * invScale)
        }
    }
}

private struct VisionOverlayView: View {
    let result: VisionAnalysisResult
    let zoomScale: CGFloat

    var body: some View {
        GeometryReader { geometry in
            let w = geometry.size.width
            let h = geometry.size.height
            let invScale = 1.0 / max(1.0, zoomScale)

            ZStack(alignment: .topLeading) {
                ForEach(result.subjects) { subject in
                    let color = sharpnessColor(subject.sharpnessLevel)
                    let rect = CGRect(
                        x: subject.boundingBox.x * w,
                        y: subject.boundingBox.y * h,
                        width: subject.boundingBox.width * w,
                        height: subject.boundingBox.height * h
                    )
                    let label = "\(subject.kind.localizedNameRU) · \(subject.sharpnessLevel.localizedNameRU)"

                    ZStack(alignment: .topLeading) {
                        RoundedRectangle(cornerRadius: 6 * invScale, style: .continuous)
                            .strokeBorder(color, lineWidth: 2.0 * invScale)
                            .background(color.opacity(0.06), in: RoundedRectangle(cornerRadius: 6 * invScale, style: .continuous))
                            .frame(width: rect.width, height: rect.height)

                        Text(label)
                            .font(.system(size: max(9, 11 * invScale), weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6 * invScale)
                            .padding(.vertical, 2 * invScale)
                            .background(color.opacity(0.88), in: Capsule())
                            .offset(y: -(20 * invScale))
                    }
                    .position(x: rect.midX, y: rect.midY)
                }

                if result.hasSignificantHorizonTilt, let angle = result.horizonAngleDegrees {
                    Canvas { context, size in
                        let cx = size.width / 2.0
                        let cy = size.height / 2.0
                        let halfLength = min(size.width * 0.32, 260)

                        // Horizontal dashed reference
                        var refPath = Path()
                        refPath.move(to: CGPoint(x: cx - halfLength, y: cy))
                        refPath.addLine(to: CGPoint(x: cx + halfLength, y: cy))
                        context.stroke(
                            refPath,
                            with: .color(.white.opacity(0.5)),
                            style: StrokeStyle(lineWidth: 1.0 * invScale, dash: [6 * invScale, 5 * invScale])
                        )

                        // Detected tilted horizon line
                        let radians = angle * .pi / 180.0
                        let dx = cos(radians) * halfLength
                        let dy = sin(radians) * halfLength
                        var tiltPath = Path()
                        tiltPath.move(to: CGPoint(x: cx - dx, y: cy - dy))
                        tiltPath.addLine(to: CGPoint(x: cx + dx, y: cy + dy))
                        context.stroke(tiltPath, with: .color(.black.opacity(0.5)), lineWidth: 3.5 * invScale)
                        context.stroke(tiltPath, with: .color(Color(red: 1.0, green: 0.72, blue: 0.22)), lineWidth: 2.0 * invScale)
                    }

                    Text(String(format: "Горизонт %+.1f°", angle))
                        .font(.system(size: max(9, 11 * invScale), weight: .semibold, design: .monospaced))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 8 * invScale)
                        .padding(.vertical, 3 * invScale)
                        .background(Color(red: 1.0, green: 0.72, blue: 0.22), in: Capsule())
                        .position(x: w / 2.0, y: (h / 2.0) - 22 * invScale)
                }
            }
            .frame(width: w, height: h)
        }
    }

    private func sharpnessColor(_ level: SharpnessLevel) -> Color {
        switch level {
        case .sharp:
            return Color(red: 0.22, green: 0.85, blue: 0.48)
        case .moderate:
            return Color(red: 1.0, green: 0.72, blue: 0.22)
        case .soft:
            return Color(red: 1.0, green: 0.30, blue: 0.26)
        }
    }
}

private struct AISuggestedCropPreviewOverlay: View {
    let crop: AICoachSuggestedCrop
    let zoomScale: CGFloat

    private static let accent = Color(red: 0.62, green: 0.48, blue: 1.0)

    var body: some View {
        GeometryReader { geometry in
            let w = geometry.size.width
            let h = geometry.size.height
            let invScale = 1.0 / max(1.0, zoomScale)
            let rect = CGRect(
                x: crop.rect.x * w,
                y: crop.rect.y * h,
                width: crop.rect.width * w,
                height: crop.rect.height * h
            )

            ZStack(alignment: .topLeading) {
                Path { path in
                    path.addRect(CGRect(origin: .zero, size: geometry.size))
                    path.addRect(rect)
                }
                .fill(Color.black.opacity(0.55), style: FillStyle(eoFill: true))

                Canvas { context, _ in
                    var gridPath = Path()
                    let tx1 = rect.minX + rect.width / 3.0
                    let tx2 = rect.minX + (rect.width * 2.0) / 3.0
                    let ty1 = rect.minY + rect.height / 3.0
                    let ty2 = rect.minY + (rect.height * 2.0) / 3.0
                    gridPath.move(to: CGPoint(x: tx1, y: rect.minY))
                    gridPath.addLine(to: CGPoint(x: tx1, y: rect.maxY))
                    gridPath.move(to: CGPoint(x: tx2, y: rect.minY))
                    gridPath.addLine(to: CGPoint(x: tx2, y: rect.maxY))
                    gridPath.move(to: CGPoint(x: rect.minX, y: ty1))
                    gridPath.addLine(to: CGPoint(x: rect.maxX, y: ty1))
                    gridPath.move(to: CGPoint(x: rect.minX, y: ty2))
                    gridPath.addLine(to: CGPoint(x: rect.maxX, y: ty2))

                    context.stroke(gridPath, with: .color(.white.opacity(0.45)), lineWidth: 0.9 * invScale)

                    let border = Path(rect)
                    context.stroke(
                        border,
                        with: .color(Self.accent),
                        style: StrokeStyle(lineWidth: 2.2 * invScale, dash: [8 * invScale, 5 * invScale])
                    )
                }

                let badgeText: String = crop.aspectLabel.map { "AI Crop · \($0)" } ?? "AI Crop"
                let badgeFontSize: CGFloat = max(9.0, 10.5 * invScale)
                let badgePadH: CGFloat = 7.0 * invScale
                let badgePadV: CGFloat = 2.5 * invScale
                let badgeX: CGFloat = rect.minX + min(rect.width * 0.5, 58.0 * invScale)
                let badgeY: CGFloat = max(14.0 * invScale, rect.minY + 14.0 * invScale)
                Text(badgeText)
                    .font(.system(size: badgeFontSize, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, badgePadH)
                    .padding(.vertical, badgePadV)
                    .background(Self.accent.opacity(0.92), in: Capsule())
                    .position(x: badgeX, y: badgeY)
            }
            .frame(width: w, height: h)
        }
    }
}
