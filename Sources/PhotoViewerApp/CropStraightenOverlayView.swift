import PhotoCoachCore
import SwiftUI

struct CropStraightenOverlayView: View {
    @Binding var cropRect: NormalizedRect
    let orientedWidth: Double
    let orientedHeight: Double
    let lockedPixelAspect: Double?
    let showFineStraightenGrid: Bool

    @State private var activeHandle: CropHandle?
    @State private var dragStartRect: NormalizedRect?

    var body: some View {
        GeometryReader { geometry in
            let w = geometry.size.width
            let h = geometry.size.height
            let rect = CGRect(
                x: cropRect.x * w,
                y: cropRect.y * h,
                width: cropRect.width * w,
                height: cropRect.height * h
            )

            ZStack {
                // Darkened outside mask (even-odd fill)
                Path { path in
                    path.addRect(CGRect(origin: .zero, size: geometry.size))
                    path.addRect(rect)
                }
                .fill(Color.black.opacity(0.62), style: FillStyle(eoFill: true))
                .allowsHitTesting(false)

                // Crop grid & border
                Canvas { context, _ in
                    let gridCount = showFineStraightenGrid ? 9 : 3
                    var gridPath = Path()
                    for i in 1..<gridCount {
                        let frac = CGFloat(i) / CGFloat(gridCount)
                        let x = rect.minX + rect.width * frac
                        let y = rect.minY + rect.height * frac
                        gridPath.move(to: CGPoint(x: x, y: rect.minY))
                        gridPath.addLine(to: CGPoint(x: x, y: rect.maxY))
                        gridPath.move(to: CGPoint(x: rect.minX, y: y))
                        gridPath.addLine(to: CGPoint(x: rect.maxX, y: y))
                    }
                    let lineOpacity = showFineStraightenGrid ? 0.55 : 0.65
                    context.stroke(gridPath, with: .color(.black.opacity(0.32)), lineWidth: 1.5)
                    context.stroke(gridPath, with: .color(.white.opacity(lineOpacity)), lineWidth: 0.75)

                    // Outer crisp white border
                    let borderPath = Path(rect)
                    context.stroke(borderPath, with: .color(.black.opacity(0.55)), lineWidth: 2.5)
                    context.stroke(borderPath, with: .color(.white.opacity(0.95)), lineWidth: 1.25)

                    // Corner L-brackets
                    let arm = min(22.0, min(rect.width, rect.height) * 0.28)
                    var brackets = Path()
                    // Top-left
                    brackets.move(to: CGPoint(x: rect.minX, y: rect.minY + arm))
                    brackets.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
                    brackets.addLine(to: CGPoint(x: rect.minX + arm, y: rect.minY))
                    // Top-right
                    brackets.move(to: CGPoint(x: rect.maxX - arm, y: rect.minY))
                    brackets.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
                    brackets.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + arm))
                    // Bottom-left
                    brackets.move(to: CGPoint(x: rect.minX, y: rect.maxY - arm))
                    brackets.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
                    brackets.addLine(to: CGPoint(x: rect.minX + arm, y: rect.maxY))
                    // Bottom-right
                    brackets.move(to: CGPoint(x: rect.maxX - arm, y: rect.maxY))
                    brackets.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                    brackets.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - arm))

                    context.stroke(brackets, with: .color(.white), style: StrokeStyle(lineWidth: 3.2, lineCap: .square))

                    // Mid-edge small bars
                    let bar = min(16.0, min(rect.width, rect.height) * 0.2)
                    var bars = Path()
                    bars.move(to: CGPoint(x: rect.midX - bar / 2, y: rect.minY))
                    bars.addLine(to: CGPoint(x: rect.midX + bar / 2, y: rect.minY))
                    bars.move(to: CGPoint(x: rect.midX - bar / 2, y: rect.maxY))
                    bars.addLine(to: CGPoint(x: rect.midX + bar / 2, y: rect.maxY))
                    bars.move(to: CGPoint(x: rect.minX, y: rect.midY - bar / 2))
                    bars.addLine(to: CGPoint(x: rect.minX, y: rect.midY + bar / 2))
                    bars.move(to: CGPoint(x: rect.maxX, y: rect.midY - bar / 2))
                    bars.addLine(to: CGPoint(x: rect.maxX, y: rect.midY + bar / 2))

                    context.stroke(bars, with: .color(.white), style: StrokeStyle(lineWidth: 3.0, lineCap: .round))
                }
                .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { value in
                        guard w > 1, h > 1 else { return }
                        if activeHandle == nil {
                            activeHandle = hitTestHandle(at: value.startLocation, in: rect)
                            dragStartRect = cropRect
                        }
                        guard let handle = activeHandle, let startRect = dragStartRect else { return }
                        let dx = Double(value.translation.width / w)
                        let dy = Double(value.translation.height / h)
                        cropRect = EditGeometryMath.resizedCropRect(
                            initial: startRect,
                            handle: handle,
                            deltaX: dx,
                            deltaY: dy,
                            orientedWidth: orientedWidth,
                            orientedHeight: orientedHeight,
                            lockedPixelAspect: lockedPixelAspect,
                            minEdge: 0.08
                        )
                    }
                    .onEnded { _ in
                        activeHandle = nil
                        dragStartRect = nil
                    }
            )
        }
    }

    private func hitTestHandle(at point: CGPoint, in rect: CGRect) -> CropHandle? {
        let cornerHit: CGFloat = 24
        let edgeHit: CGFloat = 16

        let corners: [(CropHandle, CGPoint)] = [
            (.topLeft, CGPoint(x: rect.minX, y: rect.minY)),
            (.topRight, CGPoint(x: rect.maxX, y: rect.minY)),
            (.bottomLeft, CGPoint(x: rect.minX, y: rect.maxY)),
            (.bottomRight, CGPoint(x: rect.maxX, y: rect.maxY))
        ]
        for (handle, corner) in corners {
            if hypot(point.x - corner.x, point.y - corner.y) <= cornerHit {
                return handle
            }
        }

        if abs(point.y - rect.minY) <= edgeHit && point.x >= rect.minX && point.x <= rect.maxX {
            return .top
        }
        if abs(point.y - rect.maxY) <= edgeHit && point.x >= rect.minX && point.x <= rect.maxX {
            return .bottom
        }
        if abs(point.x - rect.minX) <= edgeHit && point.y >= rect.minY && point.y <= rect.maxY {
            return .left
        }
        if abs(point.x - rect.maxX) <= edgeHit && point.y >= rect.minY && point.y <= rect.maxY {
            return .right
        }
        if rect.contains(point) {
            return .body
        }
        return nil
    }
}
