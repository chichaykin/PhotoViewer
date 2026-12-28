import PhotoCoachCore
import SwiftUI

struct CoachSectionView: View {
    @Bindable var viewModel: ViewerViewModel
    @State private var isShowingProfilePopover = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header + Profile popover button
            HStack {
                Text("ФОТО-ТРЕНЕР")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(.white.opacity(0.48))

                Spacer(minLength: 0)

                Button {
                    isShowingProfilePopover.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 10.5, weight: .medium))
                        Text("ISO ≤\(viewModel.cameraProfile.comfortableISOCeiling)")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                    }
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(.white.opacity(0.08), in: Capsule())
                }
                .buttonStyle(.plain)
                .help("Настройки камеры: потолок ISO, стабилизатор и кроп-фактор")
                .popover(isPresented: $isShowingProfilePopover, arrowEdge: .leading) {
                    CameraProfilePopoverView(viewModel: viewModel)
                }
            }

            // Scene genre selector
            HStack(spacing: 4) {
                ForEach(SceneGenre.allCases, id: \.self) { genre in
                    let isSelected = viewModel.selectedGenre == genre
                    Button {
                        viewModel.setGenre(genre)
                    } label: {
                        Text(genre.localizedNameRU)
                            .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? .black : .white.opacity(0.76))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                            .background(
                                isSelected ? Color.white : Color.white.opacity(0.08),
                                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                    .help(genre.shortDescriptionRU)
                }
            }

            if let report = viewModel.currentCoachReport {
                if !report.hasMetadata && report.findings.isEmpty {
                    Text("Недостаточно данных для анализа съёмки")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.5))
                        .padding(.vertical, 2)
                } else {
                    CoachVerdictBanner(report: report, requestedGenre: viewModel.selectedGenre)

                    if viewModel.isLoadingVision {
                        HStack(spacing: 6) {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(.white.opacity(0.6))
                            Text("Проверка резкости и горизонта (Vision)…")
                                .font(.system(size: 10.5))
                                .foregroundStyle(.white.opacity(0.55))
                        }
                    }

                    if !report.findings.isEmpty {
                        VStack(spacing: 8) {
                            ForEach(report.findings) { finding in
                                CoachFindingCard(
                                    finding: finding,
                                    isZebraVisible: viewModel.isZebraOverlayVisible,
                                    isVisionVisible: viewModel.isVisionOverlayVisible,
                                    onToggleZebra: {
                                        viewModel.toggleZebraOverlay()
                                    },
                                    onToggleVision: {
                                        viewModel.toggleVisionOverlay()
                                    },
                                    onZoomToSubject: {
                                        withAnimation(.easeInOut(duration: 0.2)) {
                                            viewModel.zoomToPrimarySubject()
                                        }
                                    }
                                )
                            }
                        }
                    }
                }
            } else if viewModel.isLoadingImage || viewModel.isLoadingHistogram {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.white.opacity(0.65))
                    Text("Анализ параметров съёмки…")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.58))
                }
                .padding(.vertical, 4)
            } else {
                Text("Откройте фото для разбора ошибок и рекомендаций")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.5))
                    .padding(.vertical, 2)
            }
        }
    }
}

private struct CoachVerdictBanner: View {
    let report: PhotoCoachReport
    let requestedGenre: SceneGenre

    private var accentColor: Color {
        if report.actionableFindingsCount == 0 {
            return Color(red: 0.22, green: 0.82, blue: 0.45)
        }
        return report.overallSeverity == .critical
            ? Color(red: 1.0, green: 0.30, blue: 0.26)
            : Color(red: 1.0, green: 0.68, blue: 0.20)
    }

    private var iconName: String {
        if report.actionableFindingsCount == 0 {
            return "checkmark.circle.fill"
        }
        return report.overallSeverity == .critical
            ? "exclamationmark.octagon.fill"
            : "exclamationmark.triangle.fill"
    }

    private var subtitle: String? {
        var parts: [String] = []
        if requestedGenre == .auto && report.effectiveGenre != .auto {
            parts.append("Сюжет: \(report.effectiveGenre.localizedNameRU)")
        }
        if let safe = report.formattedSafeShutter {
            parts.append("Порог с рук: ≤ \(safe)")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .center, spacing: 9) {
            Image(systemName: iconName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(accentColor)

            VStack(alignment: .leading, spacing: 2) {
                Text(report.actionableFindingsCount == 0 ? "Экспозиция в порядке" : report.summaryHeadline)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white)

                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.66))
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(accentColor.opacity(0.35), lineWidth: 1)
        )
    }
}

private struct CoachFindingCard: View {
    let finding: CoachFinding
    let isZebraVisible: Bool
    let isVisionVisible: Bool
    let onToggleZebra: () -> Void
    let onToggleVision: () -> Void
    let onZoomToSubject: () -> Void

    private var accentColor: Color {
        switch finding.severity {
        case .critical:
            return Color(red: 1.0, green: 0.30, blue: 0.26)
        case .warning:
            return Color(red: 1.0, green: 0.68, blue: 0.20)
        case .tip:
            return Color(red: 0.35, green: 0.68, blue: 1.0)
        case .good:
            return Color(red: 0.22, green: 0.82, blue: 0.45)
        }
    }

    private var iconName: String {
        switch finding.severity {
        case .critical, .warning:
            return "exclamationmark.triangle.fill"
        case .tip:
            return "lightbulb.fill"
        case .good:
            return "checkmark.circle.fill"
        }
    }

    private var isClippingFinding: Bool {
        finding.category == .highlightClipping || finding.category == .shadowClipping
    }

    private var isSharpnessFinding: Bool {
        finding.category == .subjectSharpness
    }

    private var isHorizonFinding: Bool {
        finding.category == .horizonTilt
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 7) {
                Image(systemName: iconName)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(accentColor)
                    .padding(.top, 1)

                Text(finding.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)
            }

            Text(finding.explanation)
                .font(.system(size: 11.2))
                .foregroundStyle(.white.opacity(0.76))
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 5) {
                Text("→ \(finding.recommendation)")
                    .font(.system(size: 11.2, weight: .medium))
                    .foregroundStyle(.white.opacity(0.92))
                    .fixedSize(horizontal: false, vertical: true)

                if let suggested = finding.suggestedExposure {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 9.5))
                            .foregroundStyle(accentColor)
                        Text(suggested.formattedSummary)
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(accentColor.opacity(0.22), in: Capsule())
                }

                if isClippingFinding {
                    Button(action: onToggleZebra) {
                        HStack(spacing: 4) {
                            Image(systemName: isZebraVisible ? "eye.fill" : "sun.max.trianglebadge.exclamationmark")
                                .font(.system(size: 9.5))
                            Text(isZebraVisible ? "Скрыть зебру (J)" : "Показать зебру (J)")
                                .font(.system(size: 10.2, weight: .semibold))
                        }
                        .foregroundStyle(isZebraVisible ? .black : .white.opacity(0.9))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(
                            isZebraVisible ? Color.white : Color.white.opacity(0.12),
                            in: Capsule()
                        )
                    }
                    .buttonStyle(.plain)
                }

                if isSharpnessFinding {
                    HStack(spacing: 6) {
                        Button(action: onZoomToSubject) {
                            HStack(spacing: 4) {
                                Image(systemName: "viewfinder.circle")
                                    .font(.system(size: 9.5))
                                Text("На лицо 100% (F)")
                                    .font(.system(size: 10.2, weight: .semibold))
                            }
                            .foregroundStyle(.white.opacity(0.92))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(.white.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.plain)

                        Button(action: onToggleVision) {
                            HStack(spacing: 4) {
                                Image(systemName: "person.crop.rectangle")
                                    .font(.system(size: 9.5))
                                Text(isVisionVisible ? "Скрыть (V)" : "Рамки (V)")
                                    .font(.system(size: 10.2, weight: .semibold))
                            }
                            .foregroundStyle(isVisionVisible ? .black : .white.opacity(0.9))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(
                                isVisionVisible ? Color.white : Color.white.opacity(0.12),
                                in: Capsule()
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                if isHorizonFinding {
                    Button(action: onToggleVision) {
                        HStack(spacing: 4) {
                            Image(systemName: "level")
                                .font(.system(size: 9.5))
                            Text(isVisionVisible ? "Скрыть горизонт (V)" : "Горизонт (V)")
                                .font(.system(size: 10.2, weight: .semibold))
                        }
                        .foregroundStyle(isVisionVisible ? .black : .white.opacity(0.9))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(
                            isVisionVisible ? Color.white : Color.white.opacity(0.12),
                            in: Capsule()
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.black.opacity(0.26), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(accentColor.opacity(0.24), lineWidth: 1)
        )
    }
}

private struct CameraProfilePopoverView: View {
    @Bindable var viewModel: ViewerViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Профиль камеры для тренера")
                .font(.system(size: 13, weight: .semibold))

            VStack(alignment: .leading, spacing: 6) {
                Text("Рабочий потолок ISO")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)

                Picker(
                    "Рабочий потолок ISO",
                    selection: Binding(
                        get: { viewModel.cameraProfile.comfortableISOCeiling },
                        set: { newValue in
                            var updated = viewModel.cameraProfile
                            updated.comfortableISOCeiling = newValue
                            viewModel.updateCameraProfile(updated)
                        }
                    )
                ) {
                    ForEach(CameraProfile.supportedISOCeilings, id: \.self) { iso in
                        Text("ISO \(iso)").tag(iso)
                    }
                }
                .labelsHidden()
            }

            Toggle(
                isOn: Binding(
                    get: { viewModel.cameraProfile.hasStabilization },
                    set: { newValue in
                        var updated = viewModel.cameraProfile
                        updated.hasStabilization = newValue
                        viewModel.updateCameraProfile(updated)
                    }
                )
            ) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Стабилизатор (IBIS / OIS)")
                        .font(.system(size: 12, weight: .medium))
                    Text("Добавляет +2.5 стопа запаса для статики")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Кроп-фактор (если нет в EXIF)")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)

                Picker(
                    "Кроп-фактор",
                    selection: Binding(
                        get: { viewModel.cameraProfile.fallbackCropPreset },
                        set: { newValue in
                            var updated = viewModel.cameraProfile
                            updated.fallbackCropPreset = newValue
                            viewModel.updateCameraProfile(updated)
                        }
                    )
                ) {
                    ForEach(SensorCropPreset.allCases, id: \.self) { preset in
                        Text(preset.localizedNameRU).tag(preset)
                    }
                }
                .labelsHidden()
            }
        }
        .padding(14)
        .frame(width: 268)
    }
}
