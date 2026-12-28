import PhotoCoachCore
import SwiftUI

struct HistogramView: View {
    let histogram: HistogramData
    @Binding var selectedChannel: HistogramChannel
    let isZebraActive: Bool
    let strings: AppStrings
    let onToggleZebra: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                ForEach(HistogramChannel.allCases, id: \.self) { channel in
                    let isSelected = selectedChannel == channel
                    Button {
                        selectedChannel = channel
                    } label: {
                        Text(channel.localizedName(in: strings.language))
                            .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? .black : .white.opacity(0.75))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                isSelected ? Color.white : Color.white.opacity(0.08),
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)
                    .help(strings.histogramChannelHelp(channel))
                }

                Spacer(minLength: 0)

                Text(String(format: "%@ %d%%", strings.meanLumaPrefix, Int((histogram.meanLuminance * 100.0).rounded())))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.55))
            }

            HistogramCanvas(histogram: histogram, channel: selectedChannel)
                .frame(height: 112)
                .background(Color.black.opacity(0.42), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(.white.opacity(0.1), lineWidth: 1)
                )

            HStack(spacing: 8) {
                ClippingBadgeButton(
                    dotColor: Color(red: 0.25, green: 0.58, blue: 1.0),
                    label: strings.shadowsLabel,
                    percent: histogram.shadowClippingPercent,
                    isActive: isZebraActive,
                    helpText: strings.zebraOverlayHelp(isVisible: isZebraActive),
                    action: onToggleZebra
                )

                Spacer(minLength: 0)

                ClippingBadgeButton(
                    dotColor: Color(red: 1.0, green: 0.28, blue: 0.24),
                    label: strings.highlightsLabel,
                    percent: histogram.highlightClippingPercent,
                    isActive: isZebraActive,
                    helpText: strings.zebraOverlayHelp(isVisible: isZebraActive),
                    action: onToggleZebra
                )
            }
        }
    }
}

private struct HistogramCanvas: View {
    let histogram: HistogramData
    let channel: HistogramChannel

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            guard w > 1, h > 1 else { return }

            // Quarter guide lines
            var guides = Path()
            for fraction in [0.25, 0.5, 0.75] {
                let x = w * fraction
                guides.move(to: CGPoint(x: x, y: 0))
                guides.addLine(to: CGPoint(x: x, y: h))
            }
            context.stroke(guides, with: .color(.white.opacity(0.08)), lineWidth: 1)

            let redNorm = histogram.normalizedBins(histogram.red)
            let greenNorm = histogram.normalizedBins(histogram.green)
            let blueNorm = histogram.normalizedBins(histogram.blue)
            let lumaNorm = histogram.normalizedBins(histogram.luminance)

            switch channel {
            case .all:
                context.blendMode = .plusLighter
                drawFilledCurve(redNorm, color: Color(red: 0.95, green: 0.22, blue: 0.22).opacity(0.42), in: &context, size: size)
                drawFilledCurve(greenNorm, color: Color(red: 0.18, green: 0.85, blue: 0.35).opacity(0.42), in: &context, size: size)
                drawFilledCurve(blueNorm, color: Color(red: 0.22, green: 0.52, blue: 1.0).opacity(0.48), in: &context, size: size)
                context.blendMode = .normal
                drawStrokedCurve(lumaNorm, color: .white.opacity(0.88), lineWidth: 1.25, in: &context, size: size)

            case .rgb:
                context.blendMode = .plusLighter
                drawFilledCurve(redNorm, color: Color(red: 0.95, green: 0.2, blue: 0.2).opacity(0.55), in: &context, size: size)
                drawFilledCurve(greenNorm, color: Color(red: 0.15, green: 0.88, blue: 0.32).opacity(0.55), in: &context, size: size)
                drawFilledCurve(blueNorm, color: Color(red: 0.2, green: 0.52, blue: 1.0).opacity(0.6), in: &context, size: size)
                context.blendMode = .normal

            case .luminance:
                drawFilledCurve(lumaNorm, color: .white.opacity(0.45), in: &context, size: size)
                drawStrokedCurve(lumaNorm, color: .white.opacity(0.92), lineWidth: 1.4, in: &context, size: size)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func makePath(for values: [Double], size: CGSize, closed: Bool) -> Path {
        var path = Path()
        guard values.count > 1 else { return path }

        let topPadding: CGFloat = 6
        let usableHeight = max(1, size.height - topPadding)
        let stepX = size.width / CGFloat(values.count - 1)

        if closed {
            path.move(to: CGPoint(x: 0, y: size.height))
        }

        for index in values.indices {
            let x = CGFloat(index) * stepX
            let y = size.height - CGFloat(values[index]) * usableHeight
            if !closed && index == 0 {
                path.move(to: CGPoint(x: x, y: y))
            } else {
                path.addLine(to: CGPoint(x: x, y: y))
            }
        }

        if closed {
            path.addLine(to: CGPoint(x: size.width, y: size.height))
            path.closeSubpath()
        }
        return path
    }

    private func drawFilledCurve(_ values: [Double], color: Color, in context: inout GraphicsContext, size: CGSize) {
        let path = makePath(for: values, size: size, closed: true)
        context.fill(path, with: .color(color))
    }

    private func drawStrokedCurve(_ values: [Double], color: Color, lineWidth: CGFloat, in context: inout GraphicsContext, size: CGSize) {
        let path = makePath(for: values, size: size, closed: false)
        context.stroke(path, with: .color(color), lineWidth: lineWidth)
    }
}

private struct ClippingBadgeButton: View {
    let dotColor: Color
    let label: String
    let percent: Double
    let isActive: Bool
    let helpText: String
    let action: () -> Void

    private var isWarning: Bool {
        percent >= 1.0
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 7, height: 7)

                Text(String(format: "%@: %.1f%%", label, percent))
                    .font(.system(size: 10.5, weight: isWarning ? .semibold : .medium, design: .monospaced))
                    .foregroundStyle(isWarning ? .white : .white.opacity(0.75))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(
                (isActive ? dotColor.opacity(0.28) : (isWarning ? dotColor.opacity(0.18) : Color.white.opacity(0.08))),
                in: Capsule()
            )
            .overlay(
                Capsule()
                    .strokeBorder(isActive ? dotColor.opacity(0.7) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .help(helpText)
    }
}
