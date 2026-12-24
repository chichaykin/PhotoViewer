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

                    Image(decorative: decoded.image, scale: 1.0, orientation: .up)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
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
