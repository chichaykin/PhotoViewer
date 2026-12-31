import PhotoCoachCore
import SwiftUI

struct CoachSectionView: View {
    @Bindable var viewModel: ViewerViewModel
    @State private var isShowingProfilePopover = false

    var body: some View {
        let s = viewModel.strings

        VStack(alignment: .leading, spacing: 10) {
            // Header + Skill toggle + Profile popover button
            HStack(spacing: 6) {
                Text(s.sectionCoach)
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(.white.opacity(0.48))

                Spacer(minLength: 0)

                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        viewModel.toggleCoachSkillLevel()
                    }
                } label: {
                    Text(viewModel.coachSkillLevel.localizedName(in: s.language))
                        .font(.system(size: 9.8, weight: .semibold))
                        .foregroundStyle(viewModel.coachSkillLevel == .beginner ? Color(red: 0.35, green: 0.72, blue: 1.0) : .white.opacity(0.78))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            viewModel.coachSkillLevel == .beginner
                                ? Color(red: 0.35, green: 0.72, blue: 1.0).opacity(0.16)
                                : Color.white.opacity(0.08),
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
                .help(s.coachSkillLevelHelp)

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
                .help(s.cameraProfileButtonHelp)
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
                        Text(genre.localizedName(in: s.language))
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
                    .help(genre.shortDescription(in: s.language))
                }
            }

            if let report = viewModel.currentCoachReport {
                if !report.hasMetadata && report.findings.isEmpty {
                    Text(s.coachInsufficientData)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.5))
                        .padding(.vertical, 2)
                } else {
                    CoachVerdictBanner(
                        report: report,
                        requestedGenre: viewModel.selectedGenre,
                        skillLevel: viewModel.coachSkillLevel,
                        strings: s
                    )

                    if viewModel.isLoadingVision {
                        HStack(spacing: 6) {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(.white.opacity(0.6))
                            Text(s.coachCheckingVision)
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
                                    strings: s,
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
                                    },
                                    onStraighten: {
                                        withAnimation(.easeOut(duration: 0.18)) {
                                            viewModel.openEditModeAndAutoStraighten()
                                        }
                                    },
                                    isGridVisible: viewModel.isGridOverlayVisible,
                                    onToggleGrid: {
                                        viewModel.toggleGridOverlay()
                                    }
                                )
                            }
                        }
                    }
                }

                // On-demand AI Coach (works with or without EXIF metadata)
                AICoachCardView(viewModel: viewModel)
                    .padding(.top, 2)
            } else if viewModel.isLoadingImage || viewModel.isLoadingHistogram {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.white.opacity(0.65))
                    Text(s.coachAnalyzing)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.58))
                }
                .padding(.vertical, 4)

                AICoachCardView(viewModel: viewModel)
                    .padding(.top, 2)
            } else {
                Text(s.coachEmptyPrompt)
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
    let skillLevel: CoachSkillLevel
    let strings: AppStrings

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

    private var hasShutterShakeWarning: Bool {
        report.findings.contains { $0.category == .shutterShake && $0.severity >= .warning }
    }

    private var subtitle: String? {
        var parts: [String] = []
        if requestedGenre == .auto && report.effectiveGenre != .auto {
            parts.append("\(strings.coachSubjectPrefix) \(report.effectiveGenre.localizedName(in: strings.language))")
        }
        if let safe = report.formattedSafeShutter(in: strings.language) {
            if skillLevel == .beginner {
                if hasShutterShakeWarning {
                    parts.append("\(strings.coachBeginnerSafeShutterPrefix) \(safe)")
                }
            } else {
                parts.append("\(strings.coachSafeShutterPrefix) \(safe)")
            }
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .center, spacing: 9) {
            Image(systemName: iconName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(accentColor)

            VStack(alignment: .leading, spacing: 2) {
                Text(report.actionableFindingsCount == 0 ? strings.coachExposureOK : report.summaryHeadline)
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
    let strings: AppStrings
    let onToggleZebra: () -> Void
    let onToggleVision: () -> Void
    let onZoomToSubject: () -> Void
    let onStraighten: () -> Void
    let isGridVisible: Bool
    let onToggleGrid: () -> Void

    @State private var isLessonExpanded = false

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

    private var isCompositionFinding: Bool {
        finding.category == .composition
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            // Title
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

            // Explanation
            Text(finding.explanation)
                .font(.system(size: 11.2))
                .foregroundStyle(.white.opacity(0.78))
                .fixedSize(horizontal: false, vertical: true)

            // Recommendation + Before/After Table (Variant 1)
            VStack(alignment: .leading, spacing: 6) {
                Text("→ \(finding.recommendation)")
                    .font(.system(size: 11.1, weight: .medium))
                    .foregroundStyle(.white.opacity(0.92))
                    .fixedSize(horizontal: false, vertical: true)

                if !finding.exposureChanges.isEmpty {
                    ExposureChangesTable(rows: finding.exposureChanges, accentColor: accentColor, strings: strings)
                } else if let suggested = finding.suggestedExposure {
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

                // Inline action buttons
                if isClippingFinding {
                    Button(action: onToggleZebra) {
                        HStack(spacing: 4) {
                            Image(systemName: isZebraVisible ? "eye.fill" : "sun.max.trianglebadge.exclamationmark")
                                .font(.system(size: 9.5))
                            Text(strings.zebraInlineTitle(isVisible: isZebraVisible))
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
                    .help(strings.zebraOverlayHelp(isVisible: isZebraVisible))
                }

                if isSharpnessFinding {
                    HStack(spacing: 6) {
                        Button(action: onZoomToSubject) {
                            HStack(spacing: 4) {
                                Image(systemName: "viewfinder.circle")
                                    .font(.system(size: 9.5))
                                Text(strings.faceZoomInlineTitle)
                                    .font(.system(size: 10.2, weight: .semibold))
                            }
                            .foregroundStyle(.white.opacity(0.92))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(.white.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .help(strings.faceZoomButtonHelp)

                        Button(action: onToggleVision) {
                            HStack(spacing: 4) {
                                Image(systemName: "person.crop.rectangle")
                                    .font(.system(size: 9.5))
                                Text(strings.boxesInlineTitle(isVisible: isVisionVisible))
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
                        .help(strings.visionOverlayHelp(isVisible: isVisionVisible))
                    }
                }

                if isCompositionFinding {
                    HStack(spacing: 6) {
                        Button(action: onToggleGrid) {
                            HStack(spacing: 4) {
                                Image(systemName: "grid")
                                    .font(.system(size: 9.5))
                                Text(strings.gridInlineTitle(isVisible: isGridVisible))
                                    .font(.system(size: 10.2, weight: .semibold))
                            }
                            .foregroundStyle(isGridVisible ? .black : .white.opacity(0.9))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(
                                isGridVisible ? Color.white : Color.white.opacity(0.12),
                                in: Capsule()
                            )
                        }
                        .buttonStyle(.plain)
                        .help(strings.gridOverlayHelp(isVisible: isGridVisible))

                        Button(action: onToggleVision) {
                            HStack(spacing: 4) {
                                Image(systemName: "person.crop.rectangle")
                                    .font(.system(size: 9.5))
                                Text(strings.boxesInlineTitle(isVisible: isVisionVisible))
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
                        .help(strings.visionOverlayHelp(isVisible: isVisionVisible))
                    }
                }

                if isHorizonFinding {
                    HStack(spacing: 6) {
                        Button(action: onStraighten) {
                            HStack(spacing: 4) {
                                Image(systemName: "crop.rotate")
                                    .font(.system(size: 9.5))
                                Text(strings.straightenInlineTitle)
                                    .font(.system(size: 10.2, weight: .semibold))
                            }
                            .foregroundStyle(.black)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(Color(red: 1.0, green: 0.72, blue: 0.22), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .help(strings.straightenInlineHelp)

                        Button(action: onToggleVision) {
                            HStack(spacing: 4) {
                                Image(systemName: "level")
                                    .font(.system(size: 9.5))
                                Text(strings.horizonInlineTitle(isVisible: isVisionVisible))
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
                        .help(strings.visionOverlayHelp(isVisible: isVisionVisible))
                    }
                }

                if isCompositionFinding {
                    HStack(spacing: 6) {
                        Button(action: onToggleGrid) {
                            HStack(spacing: 4) {
                                Image(systemName: "grid")
                                    .font(.system(size: 9.5))
                                Text(strings.gridInlineTitle(isVisible: isGridVisible))
                                    .font(.system(size: 10.2, weight: .semibold))
                            }
                            .foregroundStyle(isGridVisible ? .black : .white.opacity(0.9))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(
                                isGridVisible ? Color.white : Color.white.opacity(0.12),
                                in: Capsule()
                            )
                        }
                        .buttonStyle(.plain)
                        .help(strings.gridOverlayHelp(isVisible: isGridVisible))

                        Button(action: onToggleVision) {
                            HStack(spacing: 4) {
                                Image(systemName: "person.crop.rectangle")
                                    .font(.system(size: 9.5))
                                Text(strings.boxesInlineTitle(isVisible: isVisionVisible))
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
                        .help(strings.visionOverlayHelp(isVisible: isVisionVisible))
                    }
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            // Visual Gauge (Variant 3)
            if let gauge = finding.gauge {
                CoachGaugeView(gauge: gauge, markerColor: accentColor)
            }

            // Camera recipe (Variant 2)
            if let recipe = finding.cameraRecipe {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(accentColor.opacity(0.9))
                        .padding(.top, 2)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(strings.coachCameraRecipeHeader)
                            .font(.system(size: 9.8, weight: .bold))
                            .foregroundStyle(.white.opacity(0.62))
                        Text(recipe)
                            .font(.system(size: 10.8))
                            .foregroundStyle(.white.opacity(0.86))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }

            // Expandable Mini-Lesson (Variant 2)
            if let lesson = finding.miniLesson {
                VStack(alignment: .leading, spacing: 5) {
                    Button {
                        withAnimation(.easeOut(duration: 0.18)) {
                            isLessonExpanded.toggle()
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: isLessonExpanded ? "book.fill" : "book.closed")
                                .font(.system(size: 10))
                            Text(strings.coachMiniLessonTitle)
                                .font(.system(size: 10.5, weight: .semibold))
                            Spacer(minLength: 0)
                            Image(systemName: isLessonExpanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 9.5, weight: .semibold))
                        }
                        .foregroundStyle(.white.opacity(0.72))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                    }
                    .buttonStyle(.plain)
                    .help(strings.coachMiniLessonHelp)

                    if isLessonExpanded {
                        Text(lesson)
                            .font(.system(size: 10.8))
                            .foregroundStyle(.white.opacity(0.78))
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(accentColor.opacity(0.24), lineWidth: 1)
        )
    }
}

private struct CoachGaugeView: View {
    let gauge: CoachGauge
    let markerColor: Color

    private var gradientColors: [Color] {
        let red = Color(red: 0.95, green: 0.30, blue: 0.28).opacity(0.85)
        let amber = Color(red: 0.98, green: 0.70, blue: 0.22).opacity(0.85)
        let green = Color(red: 0.22, green: 0.80, blue: 0.48).opacity(0.85)
        return gauge.direction == .higherIsBetter ? [red, amber, green] : [green, amber, red]
    }

    var body: some View {
        VStack(spacing: 4) {
            Text("\(gauge.currentLabel)  →  \(gauge.targetLabel)")
                .font(.system(size: 9.8, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.86))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .center)

            GeometryReader { geo in
                let width = max(1, geo.size.width)
                let targetX = width * gauge.targetPosition
                let currentX = min(width - 5, max(5, width * gauge.currentPosition))

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(LinearGradient(colors: gradientColors, startPoint: .leading, endPoint: .trailing))
                        .frame(height: 6)

                    // Safe threshold tick
                    Rectangle()
                        .fill(.white.opacity(0.95))
                        .frame(width: 2, height: 12)
                        .offset(x: targetX - 1)

                    // Current value marker
                    Circle()
                        .fill(markerColor)
                        .frame(width: 11, height: 11)
                        .overlay(Circle().strokeBorder(.white, lineWidth: 1.5))
                        .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
                        .offset(x: currentX - 5.5)
                }
                .frame(height: 14)
            }
            .frame(height: 14)

            HStack {
                Text(gauge.leftLabel)
                    .font(.system(size: 9.2))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(gauge.rightLabel)
                    .font(.system(size: 9.2))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .background(.black.opacity(0.2), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

private struct ExposureChangesTable: View {
    let rows: [ExposureChangeRow]
    let accentColor: Color
    let strings: AppStrings

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(strings.coachCompareHeaderParam)
                    .frame(width: 68, alignment: .leading)
                Text(strings.coachCompareHeaderNow)
                    .frame(width: 52, alignment: .center)
                Text("")
                    .frame(width: 12)
                Text(strings.coachCompareHeaderBetter)
                    .frame(width: 58, alignment: .center)
                Spacer(minLength: 0)
            }
            .font(.system(size: 9.2, weight: .semibold))
            .foregroundStyle(.white.opacity(0.45))

            ForEach(rows) { row in
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text(row.parameter)
                            .font(.system(size: 10.4, weight: .medium))
                            .foregroundStyle(.white.opacity(row.didChange ? 0.92 : 0.56))
                            .frame(width: 68, alignment: .leading)

                        Text(row.currentValue)
                            .font(.system(size: 10.4, design: .monospaced))
                            .foregroundStyle(.white.opacity(row.didChange ? 0.65 : 0.5))
                            .strikethrough(row.didChange, color: .white.opacity(0.35))
                            .frame(width: 52, alignment: .center)

                        Image(systemName: row.didChange ? "arrow.right" : "equal")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(row.didChange ? accentColor : .white.opacity(0.3))
                            .frame(width: 12)

                        Text(row.suggestedValue)
                            .font(.system(size: 10.5, weight: row.didChange ? .bold : .regular, design: .monospaced))
                            .foregroundStyle(row.didChange ? Color(red: 0.35, green: 0.92, blue: 0.58) : .white.opacity(0.5))
                            .frame(width: 58, alignment: .center)

                        Spacer(minLength: 0)
                    }

                    if row.didChange {
                        Text(row.reason)
                            .font(.system(size: 9.6))
                            .foregroundStyle(.white.opacity(0.62))
                            .padding(.leading, 2)
                    }
                }
                .padding(.vertical, row.didChange ? 3 : 1)
                .padding(.horizontal, 5)
                .background(
                    row.didChange ? accentColor.opacity(0.12) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                )
            }
        }
        .padding(.top, 2)
    }
}

private struct CameraProfilePopoverView: View {
    @Bindable var viewModel: ViewerViewModel

    var body: some View {
        let s = viewModel.strings

        VStack(alignment: .leading, spacing: 14) {
            Text(s.cameraProfileTitle)
                .font(.system(size: 13, weight: .semibold))

            VStack(alignment: .leading, spacing: 6) {
                Text(s.coachSkillLevelTitle)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)

                Picker(
                    s.coachSkillLevelTitle,
                    selection: Binding(
                        get: { viewModel.coachSkillLevel },
                        set: { viewModel.setCoachSkillLevel($0) }
                    )
                ) {
                    ForEach(CoachSkillLevel.allCases, id: \.self) { level in
                        Text(level.localizedName(in: s.language)).tag(level)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text(s.isoCeilingTitle)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)

                Picker(
                    s.isoCeilingTitle,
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
                    Text(s.stabilizationTitle)
                        .font(.system(size: 12, weight: .medium))
                    Text(s.stabilizationSubtitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(s.cropFactorTitle)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)

                Picker(
                    s.cropFactorTitle,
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
                        Text(preset.localizedName(in: s.language)).tag(preset)
                    }
                }
                .labelsHidden()
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text(s.languageMenuTitle)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)

                Picker(
                    s.languageMenuTitle,
                    selection: Binding(
                        get: { viewModel.appLanguage },
                        set: { viewModel.setAppLanguage($0) }
                    )
                ) {
                    ForEach(AppLanguage.allCases, id: \.self) { lang in
                        Text(lang.displayName(in: s.language)).tag(lang)
                    }
                }
                .labelsHidden()
            }
        }
        .padding(14)
        .frame(width: 276)
    }
}
