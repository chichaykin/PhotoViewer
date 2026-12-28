import AppKit
import SwiftUI

struct PhotoCanvasView: View {
    @Bindable var viewModel: ViewerViewModel

    @State private var gestureBaseScale: CGFloat?
    @State private var gestureBaseOffset: CGSize?

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black

                if let decoded = viewModel.currentDecoded {
                    let fitSize = viewModel.fitSize

                    ZStack {
                        Image(decorative: decoded.image, scale: 1.0, orientation: .up)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fit)

                        if viewModel.isZebraOverlayVisible,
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
                        withAnimation(.easeInOut(duration: 0.2)) {
                            viewModel.toggleFitAndActualSize(anchorInViewport: value.location)
                        }
                    }
            )
            .simultaneousGesture(
                MagnifyGesture()
                    .onChanged { value in
                        let base = gestureBaseScale ?? viewModel.zoomScale
                        if gestureBaseScale == nil {
                            gestureBaseScale = base
                        }
                        let proposed = min(max(base * value.magnification, 1.0), viewModel.maxZoomScale)
                        viewModel.zoomScale = proposed
                        viewModel.panOffset = viewModel.clampedPanOffset(viewModel.panOffset, forScale: proposed)
                    }
                    .onEnded { _ in
                        if viewModel.zoomScale <= 1.03 {
                            withAnimation(.easeOut(duration: 0.18)) {
                                viewModel.resetZoom()
                            }
                        }
                        gestureBaseScale = nil
                    }
            )
            .simultaneousGesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { value in
                        guard viewModel.isZoomed else { return }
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
                    }
            )
        }
        .ignoresSafeArea()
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
