import Foundation
import PhotoCoachCore
import SwiftUI

struct InspectorPanelView: View {
    @Bindable var viewModel: ViewerViewModel

    private static let captureDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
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
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                // 1. Histogram
                InspectorSection(title: "ГИСТОГРАММА") {
                    if let result = viewModel.currentHistogramResult {
                        HistogramView(
                            histogram: result.histogram,
                            selectedChannel: $viewModel.histogramChannel,
                            isZebraActive: viewModel.isZebraOverlayVisible,
                            onToggleZebra: {
                                viewModel.toggleZebraOverlay()
                            }
                        )
                    } else if viewModel.isLoadingHistogram || viewModel.isLoadingImage {
                        HStack(spacing: 8) {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.white.opacity(0.7))
                            Text("Расчёт гистограммы…")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.white.opacity(0.6))
                        }
                        .frame(maxWidth: .infinity, minHeight: 72, alignment: .center)
                    } else {
                        Text("Нет данных гистограммы")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.5))
                            .frame(maxWidth: .infinity, minHeight: 48, alignment: .center)
                    }
                }

                Divider().overlay(.white.opacity(0.1))

                // 2. Exposure Triangle
                let metadata = viewModel.currentMetadata
                InspectorSection(title: "ПАРАМЕТРЫ СЪЁМКИ") {
                    if let metadata, metadata.hasShootingMetadata {
                        LazyVGrid(columns: [
                            GridItem(.flexible(), spacing: 8),
                            GridItem(.flexible(), spacing: 8)
                        ], spacing: 8) {
                            ExposureTile(label: "Выдержка", value: metadata.formattedShutterSpeed ?? "—", systemImage: "timer")
                            ExposureTile(label: "Диафрагма", value: metadata.formattedAperture ?? "—", systemImage: "camera.aperture")
                            ExposureTile(label: "ISO", value: metadata.iso.map { "\($0)" } ?? "—", systemImage: "gauge.with.dots.needle.67percent")
                            ExposureTile(label: "Коррекция", value: metadata.formattedExposureBias ?? "—", systemImage: "plusminus")
                        }
                    } else {
                        Text("EXIF-метаданные съёмки отсутствуют")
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
                        InspectorSection(title: "КАМЕРА И ОПТИКА") {
                            InspectorRow(label: "Камера", value: metadata.cameraDisplayName)
                            InspectorRow(label: "Объектив", value: metadata.lensModel)
                            InspectorRow(label: "Фокусное", value: metadata.formattedFocalLength)
                            InspectorRow(label: "Макс. светосила", value: metadata.formattedMaxAperture)
                        }
                    }

                    // 4. Exposure Details
                    if metadata.exposureProgram != nil || metadata.meteringMode != nil || metadata.flashFired != nil || metadata.whiteBalanceAuto != nil || metadata.captureDate != nil {
                        Divider().overlay(.white.opacity(0.1))
                        InspectorSection(title: "ЭКСПОЗИЦИЯ И СЪЁМКА") {
                            InspectorRow(label: "Режим", value: metadata.exposureProgram?.localizedNameRU)
                            InspectorRow(label: "Экспозамер", value: metadata.meteringMode?.localizedNameRU)
                            InspectorRow(label: "Вспышка", value: metadata.flashFired.map { $0 ? "Сработала" : "Не сработала" })
                            InspectorRow(label: "Баланс белого", value: metadata.whiteBalanceAuto.map { $0 ? "Авто" : "Ручной" })
                            InspectorRow(label: "Дата съёмки", value: metadata.captureDate.map { Self.captureDateFormatter.string(from: $0) })
                        }
                    }
                }

                // 5. File Info
                if let asset = viewModel.currentAsset {
                    Divider().overlay(.white.opacity(0.1))
                    InspectorSection(title: "ФАЙЛ") {
                        InspectorRow(label: "Подпапка", value: viewModel.currentRelativeSubfolderPath)
                        InspectorRow(label: "Формат", value: asset.badgeLabel)
                        InspectorRow(label: "Разрешение", value: resolutionSummary(metadata: metadata))
                        InspectorRow(label: "Размер", value: Self.byteCountFormatter.string(fromByteCount: asset.fileSizeBytes))
                        InspectorRow(label: "Профиль", value: metadata?.colorProfileName)
                        if asset.isPairedRawAndJpeg {
                            InspectorRow(label: "JPEG/HEIC", value: asset.jpegURL?.lastPathComponent)
                            InspectorRow(label: "RAW", value: asset.rawURL?.lastPathComponent)
                        } else {
                            InspectorRow(label: "Имя файла", value: asset.displayURL.lastPathComponent)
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
