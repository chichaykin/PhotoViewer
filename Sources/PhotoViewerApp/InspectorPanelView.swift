import Foundation
import PhotoCoachCore
import SwiftUI

struct SidebarDockView: View {
    let side: PanelSide
    var width: CGFloat = 312
    @Bindable var viewModel: ViewerViewModel
    @State private var isTailDropTargeted = false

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
        let visibleWidgets = viewModel.workspaceLayout.visibleWidgets(for: side)

        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(visibleWidgets) { placement in
                    InspectorWidgetCard(
                        placement: placement,
                        side: side,
                        viewModel: viewModel,
                        summaryBadge: collapsedSummary(for: placement.id, strings: s)
                    ) {
                        widgetContent(for: placement.id, strings: s)
                    }
                }

                // Tail drop target so users can drag any widget to the bottom of this sidebar
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isTailDropTargeted ? Color.accentColor.opacity(0.18) : Color.clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                isTailDropTargeted ? Color.accentColor.opacity(0.85) : Color.clear,
                                style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])
                            )
                    )
                    .overlay {
                        if isTailDropTargeted {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.down.to.line")
                                    .font(.system(size: 10, weight: .semibold))
                                Text(s.dropZoneAppendLabel)
                                    .font(.system(size: 10.5, weight: .medium))
                            }
                            .foregroundStyle(Color.accentColor)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .contentShape(Rectangle())
                    .dropDestination(for: String.self) { items, _ in
                        guard let raw = items.first,
                              let widgetID = InspectorWidgetID.fromDragPayload(raw) else {
                            return false
                        }
                        withAnimation(.easeOut(duration: 0.18)) {
                            viewModel.moveWidget(widgetID, toSide: side, before: nil)
                        }
                        return true
                    } isTargeted: { targeted in
                        withAnimation(.easeOut(duration: 0.12)) {
                            isTailDropTargeted = targeted
                        }
                    }
            }
            .padding(10)
        }
        .frame(width: width)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(0.14), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 18, y: 6)
    }

    @ViewBuilder
    private func widgetContent(for id: InspectorWidgetID, strings s: AppStrings) -> some View {
        switch id {
        case .histogram:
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
                .frame(maxWidth: .infinity, minHeight: 68, alignment: .center)
            } else {
                Text(s.noHistogramData)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.5))
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .center)
            }

        case .shootingParams:
            let metadata = viewModel.currentMetadata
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

        case .photoCoach:
            CoachSectionView(viewModel: viewModel, panelSide: side, showsSectionTitle: false)

        case .aiCoach:
            AICoachCardView(viewModel: viewModel, panelSide: side, embeddedInWidgetCard: true)

        case .cameraOptics:
            let metadata = viewModel.currentMetadata
            if let metadata,
               metadata.cameraDisplayName != nil || metadata.lensModel != nil || metadata.formattedFocalLength != nil || metadata.formattedMaxAperture != nil {
                VStack(alignment: .leading, spacing: 6) {
                    InspectorRow(label: s.labelCamera, value: metadata.cameraDisplayName)
                    InspectorRow(label: s.labelLens, value: metadata.lensModel)
                    InspectorRow(label: s.labelFocal, value: metadata.formattedFocalLength)
                    InspectorRow(label: s.labelMaxAperture, value: metadata.formattedMaxAperture)
                }
            } else {
                Text(s.noExifData)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.5))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 2)
            }

        case .exposureCapture:
            let metadata = viewModel.currentMetadata
            if let metadata,
               metadata.exposureProgram != nil || metadata.meteringMode != nil || metadata.flashFired != nil || metadata.whiteBalanceAuto != nil || metadata.captureDate != nil {
                VStack(alignment: .leading, spacing: 6) {
                    InspectorRow(label: s.labelProgram, value: metadata.exposureProgram?.localizedName(in: s.language))
                    InspectorRow(label: s.labelMetering, value: metadata.meteringMode?.localizedName(in: s.language))
                    InspectorRow(label: s.labelFlash, value: metadata.flashFired.map { $0 ? s.flashFiredText : s.flashOffText })
                    InspectorRow(label: s.labelWB, value: metadata.whiteBalanceAuto.map { $0 ? s.wbAutoText : s.wbManualText })
                    InspectorRow(label: s.labelCaptureDate, value: metadata.captureDate.map { dateFormatter(for: s.language).string(from: $0) })
                }
            } else {
                Text(s.noExifData)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white.opacity(0.5))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 2)
            }

        case .fileInfo:
            if let asset = viewModel.currentAsset {
                VStack(alignment: .leading, spacing: 6) {
                    InspectorRow(label: s.labelSubfolder, value: viewModel.currentRelativeSubfolderPath)
                    InspectorRow(label: s.labelFormat, value: asset.badgeLabel)
                    InspectorRow(label: s.labelResolution, value: resolutionSummary(metadata: viewModel.currentMetadata))
                    InspectorRow(label: s.labelSize, value: Self.byteCountFormatter.string(fromByteCount: asset.fileSizeBytes))
                    InspectorRow(label: s.labelProfile, value: viewModel.currentMetadata?.colorProfileName)
                    if asset.isPairedRawAndJpeg {
                        InspectorRow(label: "JPEG/HEIC", value: asset.jpegURL?.lastPathComponent)
                        InspectorRow(label: "RAW", value: asset.rawURL?.lastPathComponent)
                    } else {
                        InspectorRow(label: s.labelFileName, value: asset.displayURL.lastPathComponent)
                    }
                }
            }
        }
    }

    private func collapsedSummary(for id: InspectorWidgetID, strings s: AppStrings) -> String? {
        switch id {
        case .photoCoach:
            guard let report = viewModel.currentCoachReport, report.hasMetadata || !report.findings.isEmpty else {
                return nil
            }
            return s.coachStatusLabel(for: report)
        case .aiCoach:
            if viewModel.isLoadingAICoach {
                return "AI…"
            }
            if viewModel.currentAICritique != nil {
                return "AI ✓"
            }
            return viewModel.aiCoachSettings.provider.shortName
        case .histogram:
            guard let result = viewModel.currentHistogramResult else { return nil }
            return "\(Int((result.histogram.meanLuminance * 100.0).rounded()))%"
        case .shootingParams:
            return viewModel.currentMetadata?.compactExposureLine
        case .cameraOptics:
            return viewModel.currentMetadata?.formattedFocalLength ?? viewModel.currentMetadata?.cameraDisplayName
        case .exposureCapture:
            return viewModel.currentMetadata?.exposureProgram?.localizedName(in: s.language)
        case .fileInfo:
            guard let asset = viewModel.currentAsset else { return nil }
            let size = Self.byteCountFormatter.string(fromByteCount: asset.fileSizeBytes)
            return "\(asset.badgeLabel) · \(size)"
        }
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

private struct InspectorWidgetCard<Content: View>: View {
    let placement: InspectorWidgetPlacement
    let side: PanelSide
    @Bindable var viewModel: ViewerViewModel
    let summaryBadge: String?
    @ViewBuilder let content: Content

    @State private var isDropTargeted = false

    private let aiAccent = Color(red: 0.62, green: 0.48, blue: 1.0)

    private var accentBorder: Color {
        if isDropTargeted {
            return Color.accentColor
        }
        if placement.id == .aiCoach {
            return aiAccent.opacity(0.28)
        }
        return Color.white.opacity(0.09)
    }

    private var cardBackground: Color {
        if placement.id == .aiCoach {
            return aiAccent.opacity(0.07)
        }
        return Color.white.opacity(0.04)
    }

    var body: some View {
        let s = viewModel.strings
        let canMoveUp = viewModel.workspaceLayout.canMoveUp(placement.id, visibleOnly: true)
        let canMoveDown = viewModel.workspaceLayout.canMoveDown(placement.id, visibleOnly: true)

        VStack(alignment: .leading, spacing: placement.isCollapsed ? 0 : 9) {
            // Header bar (only the drag handle + title region is draggable so inner controls work normally)
            HStack(spacing: 5) {
                HStack(spacing: 5) {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.32))
                        .help(s.widgetDragHelp())

                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            viewModel.toggleWidgetCollapsed(placement.id)
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: placement.isCollapsed ? "chevron.right" : "chevron.down")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(.white.opacity(0.45))
                                .frame(width: 9)

                            if placement.id == .aiCoach {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 9.8, weight: .semibold))
                                    .foregroundStyle(aiAccent)
                            }

                            Text(placement.id.localizedSectionHeader(in: s.language))
                                .font(.system(size: 9.8, weight: .bold))
                                .tracking(0.55)
                                .foregroundStyle(.white.opacity(placement.id == .aiCoach ? 0.78 : 0.62))
                                .lineLimit(1)

                            if placement.isCollapsed, let summaryBadge, !summaryBadge.isEmpty {
                                Text(summaryBadge)
                                    .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.58))
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(.white.opacity(0.08), in: Capsule())
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(s.widgetCollapseHelp(isCollapsed: placement.isCollapsed))
                }
                .contentShape(Rectangle())
                .draggable(placement.id.dragPayload) {
                    HStack(spacing: 6) {
                        Image(systemName: placement.id.systemImage)
                            .font(.system(size: 11, weight: .semibold))
                        Text(placement.id.localizedTitle(in: s.language))
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.accentColor.opacity(0.92), in: Capsule())
                }

                // Quick move to opposite panel
                Button {
                    withAnimation(.easeOut(duration: 0.18)) {
                        viewModel.flipWidgetSide(placement.id)
                    }
                } label: {
                    Image(systemName: side == .left ? "arrow.right.to.line" : "arrow.left.to.line")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.45))
                        .frame(width: 20, height: 20)
                        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .buttonStyle(.plain)
                .help(s.widgetMoveToSideTitle(side.opposite))

                // Per-widget menu
                Menu {
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            viewModel.toggleWidgetCollapsed(placement.id)
                        }
                    } label: {
                        Label(
                            s.widgetCollapseActionTitle(isCollapsed: placement.isCollapsed),
                            systemImage: placement.isCollapsed ? "chevron.down" : "chevron.right"
                        )
                    }

                    Button {
                        withAnimation(.easeOut(duration: 0.18)) {
                            viewModel.flipWidgetSide(placement.id)
                        }
                    } label: {
                        Label(
                            s.widgetMoveToSideTitle(side.opposite),
                            systemImage: side == .left ? "arrow.right.to.line" : "arrow.left.to.line"
                        )
                    }

                    Divider()

                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            viewModel.moveWidgetUp(placement.id, visibleOnly: true)
                        }
                    } label: {
                        Label(s.widgetMoveUpTitle, systemImage: "arrow.up")
                    }
                    .disabled(!canMoveUp)

                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            viewModel.moveWidgetDown(placement.id, visibleOnly: true)
                        }
                    } label: {
                        Label(s.widgetMoveDownTitle, systemImage: "arrow.down")
                    }
                    .disabled(!canMoveDown)

                    Divider()

                    Button(role: .destructive) {
                        withAnimation(.easeOut(duration: 0.16)) {
                            viewModel.toggleWidgetVisibility(placement.id)
                        }
                    } label: {
                        Label(s.widgetHideTitle, systemImage: "eye.slash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.45))
                        .frame(width: 20, height: 20)
                        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help(s.widgetActionsHelp)
            }
            .contextMenu {
                Button(s.widgetCollapseActionTitle(isCollapsed: placement.isCollapsed)) {
                    withAnimation(.easeOut(duration: 0.16)) {
                        viewModel.toggleWidgetCollapsed(placement.id)
                    }
                }
                Button(s.widgetMoveToSideTitle(side.opposite)) {
                    withAnimation(.easeOut(duration: 0.18)) {
                        viewModel.flipWidgetSide(placement.id)
                    }
                }
                Button(s.widgetMoveUpTitle) {
                    withAnimation(.easeOut(duration: 0.16)) {
                        viewModel.moveWidgetUp(placement.id, visibleOnly: true)
                    }
                }
                .disabled(!canMoveUp)
                Button(s.widgetMoveDownTitle) {
                    withAnimation(.easeOut(duration: 0.16)) {
                        viewModel.moveWidgetDown(placement.id, visibleOnly: true)
                    }
                }
                .disabled(!canMoveDown)
                Divider()
                Button(s.widgetHideTitle) {
                    withAnimation(.easeOut(duration: 0.16)) {
                        viewModel.toggleWidgetVisibility(placement.id)
                    }
                }
            }

            if !placement.isCollapsed {
                content
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(accentBorder, lineWidth: isDropTargeted ? 2 : 1)
        )
        .dropDestination(for: String.self) { items, _ in
            guard let raw = items.first,
                  let draggedID = InspectorWidgetID.fromDragPayload(raw) else {
                return false
            }
            guard draggedID != placement.id else { return false }
            withAnimation(.easeOut(duration: 0.18)) {
                viewModel.dropWidgetOnto(draggedID, targetID: placement.id, side: side)
            }
            return true
        } isTargeted: { targeted in
            withAnimation(.easeOut(duration: 0.12)) {
                isDropTargeted = targeted
            }
        }
    }
}

struct SidebarEdgeDropTarget: View {
    let side: PanelSide
    @Bindable var viewModel: ViewerViewModel
    @State private var isTargeted = false

    var body: some View {
        let s = viewModel.strings

        ZStack {
            if isTargeted {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.accentColor.opacity(0.22))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
                    )
                    .overlay {
                        VStack(spacing: 8) {
                            Image(systemName: side == .left ? "sidebar.left" : "sidebar.right")
                                .font(.system(size: 18, weight: .semibold))
                            Text(s.dropZoneLabel(for: side))
                                .font(.system(size: 10.5, weight: .semibold))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 6)
                        }
                        .foregroundStyle(.white)
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 6)
            } else {
                Color.clear
            }
        }
        .frame(width: isTargeted ? 96 : 14)
        .frame(maxHeight: .infinity)
        .contentShape(Rectangle())
        .dropDestination(for: String.self) { items, _ in
            guard let raw = items.first,
                  let widgetID = InspectorWidgetID.fromDragPayload(raw) else {
                return false
            }
            withAnimation(.easeOut(duration: 0.18)) {
                viewModel.moveWidget(widgetID, toSide: side, before: nil)
            }
            return true
        } isTargeted: { targeted in
            withAnimation(.easeOut(duration: 0.14)) {
                isTargeted = targeted
            }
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
                    .frame(width: 92, alignment: .leading)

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
