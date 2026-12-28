import Foundation
import PhotoCoachCore
import SwiftUI

struct InspectorPanelView: View {
    @Bindable var viewModel: ViewerViewModel

    private static let captureDateFormatterRU: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateStyle = .medium
        formatter.timeStyle = .medium
        return formatter
    }()

    private static let captureDateFormatterEN: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.dateStyle = .medium
        formatter.timeStyle = .medium
        return formatter
    }()

    private static let byteCountFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter
    }()

    var body: some View {
        let s = viewModel.strings

        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                // 1. Histogram
                InspectorSection(title: s.sectionHistogram) {
                    if let result = viewModel.currentHistogramResult {
                        HistogramView(
                            histogram: result.histogram,
                            selectedChannel: $viewModel.histogramChannel,
                            isZebraActive: viewModel.isZebraOverlayVisible,
                            strings: s,
                            onToggleZebra: {
                                viewModel.toggleZebraOverlay()
                            }
                        )
                    } else if viewModel.isLoadingHistogram || viewModel.isLoadingImage {
                        HStack(spacing: 8) {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.white.opacity(0.7))
                            Text(s.calculatingHistogram)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.white.opacity(0.6))
                        }
                        .frame(maxWidth: .infinity, minHeight: 72, alignment: .center)
                    } else {
                        Text(s.noHistogramData)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.5))
                            .frame(maxWidth: .infinity, minHeight: 48, alignment: .center)
                    }
                }

                Divider().overlay(.white.opacity(0.1))

                // 2. Exposure Triangle
                let metadata = viewModel.currentMetadata
                InspectorSection(title: s.sectionShootingParams) {
                    if let metadata, metadata.hasShootingMetadata {
                        LazyVGrid(columns: [
                            GridItem(.flexible(), spacing: 8),
                            GridItem(.flexible(), spacing: 8)
                        ], spacing: 8) {
                            ExposureTile(label: s.labelShutter, value: metadata.formattedShutterSpeed ?? "—", systemImage: "timer")
                            ExposureTile(label: s.labelAperture, value: metadata.formattedAperture ?? "—", systemImage: "camera.aperture")
                            ExposureTile(label: s.labelISO, value: metadata.iso.map { "\($0)" } ?? "—", systemImage: "gauge.with.dots.needle.67percent")
                            ExposureTile(label: s.labelBias, value: metadata.formattedExposureBias ?? "—", systemImage: "plusminus")
                        }
                    } else {
                        Text(s.noExifData)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.5))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 2)
                    }
                }

                // 3. Photo Coach
                Divider().overlay(.white.opacity(0.1))
                CoachSectionView(viewModel: viewModel)

                if let metadata, metadata.hasShootingMetadata {
                    // 4. Camera & Optics
                    if metadata.cameraDisplayName != nil || metadata.lensModel != nil || metadata.formattedFocalLength != nil || metadata.formattedMaxAperture != nil {
                        Divider().overlay(.white.opacity(0.1))
                        InspectorSection(title: s.sectionCameraOptics) {
                            InspectorRow(label: s.labelCamera, value: metadata.cameraDisplayName)
                            InspectorRow(label: s.labelLens, value: metadata.lensModel)
                            InspectorRow(label: s.labelFocal, value: metadata.formattedFocalLength)
                            InspectorRow(label: s.labelMaxAperture, value: metadata.formattedMaxAperture)
                        }
                    }

                    // 5. Exposure Details
                    if metadata.exposureProgram != nil || metadata.meteringMode != nil || metadata.flashFired != nil || metadata.whiteBalanceAuto != nil || metadata.captureDate != nil {
                        Divider().overlay(.white.opacity(0.1))
                        InspectorSection(title: s.sectionExposureCapture) {
                            InspectorRow(label: s.labelProgram, value: metadata.exposureProgram?.localizedName(in: s.language))
                            InspectorRow(label: s.labelMetering, value: metadata.meteringMode?.localizedName(in: s.language))
                            InspectorRow(label: s.labelFlash, value: metadata.flashFired.map { $0 ? s.flashFiredText : s.flashOffText })
                            InspectorRow(label: s.labelWB, value: metadata.whiteBalanceAuto.map { $0 ? s.wbAutoText : s.wbManualText })
                            InspectorRow(label: s.labelCaptureDate, value: metadata.captureDate.map { dateFormatter(for: s.language).string(from: $0) })
                        }
                    }
                }

                // 6. File Info
                if let asset = viewModel.currentAsset {
                    Divider().overlay(.white.opacity(0.1))
                    InspectorSection(title: s.sectionFile) {
                        InspectorRow(label: s.labelSubfolder, value: viewModel.currentRelativeSubfolderPath)
                        InspectorRow(label: s.labelFormat, value: asset.badgeLabel)
                        InspectorRow(label: s.labelResolution, value: resolutionSummary(metadata: metadata))
                        InspectorRow(label: s.labelSize, value: Self.byteCountFormatter.string(fromByteCount: asset.fileSizeBytes))
                        InspectorRow(label: s.labelProfile, value: metadata?.colorProfileName)
                        if asset.isPairedRawAndJpeg {
                            InspectorRow(label: "JPEG/HEIC", value: asset.jpegURL?.lastPathComponent)
                            InspectorRow(label: "RAW", value: asset.rawURL?.lastPathComponent)
                        } else {
                            InspectorRow(label: s.labelFileName, value: asset.displayURL.lastPathComponent)
                        }
                    }
                }
            }
            .padding(14)
        }
        .frame(width: 324)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(0.14), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 18, y: 6)
    }

    private func dateFormatter(for language: ResolvedLanguage) -> DateFormatter {
        language == .russian ? Self.captureDateFormatterRU : Self.captureDateFormatterEN
    }

    private func resolutionSummary(metadata: PhotoMetadata?) -> String? {
        guard let dims = viewModel.dimensionsText else { return nil }
        if let mp = metadata?.megapixelsText {
            return "\(dims) (\(mp))"
        }
        return dims
    }
}

private struct InspectorSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 10, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(.white.opacity(0.48))

            content
        }
    }
}

private struct ExposureTile: View {
    let label: String
    let value: String
    let systemImage: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: systemImage)
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.48))
                Text(label)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.58))
            }

            Text(value)
                .font(.system(size: 14.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(.white.opacity(0.08), lineWidth: 1)
        )
    }
}

private struct InspectorRow: View {
    let label: String
    let value: String?

    var body: some View {
        if let value, !value.isEmpty {
            HStack(alignment: .top, spacing: 8) {
                Text(label)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.54))
                    .frame(width: 96, alignment: .leading)

                Text(value)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.92))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .multilineTextAlignment(.trailing)
                    .textSelection(.enabled)
            }
        }
    }
}
