import AppKit
import PhotoCoachCore
import SwiftUI

struct TopHUDBar: View {
    @Bindable var viewModel: ViewerViewModel

    var body: some View {
        let s = viewModel.strings

        HStack(spacing: 10) {
            // Left: quick open, left panel toggle, folder & filename
            HStack(spacing: 6) {
                HUDIconButton(systemName: "folder", help: s.openButtonHelp) {
                    viewModel.presentOpenPanel()
                }

                HUDIconButton(
                    systemName: "sidebar.left",
                    isActive: viewModel.isEffectiveLeftSidebarVisible,
                    help: s.leftSidebarHelp(isVisible: viewModel.isEffectiveLeftSidebarVisible)
                ) {
                    withAnimation(.easeOut(duration: 0.18)) {
                        viewModel.toggleLeftSidebar()
                    }
                }

                HUDDivider()

                if let folderURL = viewModel.folderURL {
                    Text(folderURL.lastPathComponent)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                    Text("/")
                        .foregroundStyle(.white.opacity(0.24))
                }

                if let relativeSubfolder = viewModel.currentRelativeSubfolderPath {
                    Text(relativeSubfolder)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text("/")
                        .foregroundStyle(.white.opacity(0.24))
                }

                if let asset = viewModel.currentAsset {
                    Text(asset.displayName)
                        .font(.system(size: 12.8, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Text(asset.badgeLabel)
                        .font(.system(size: 9.8, weight: .bold, design: .rounded))
                        .foregroundStyle(asset.isPairedRawAndJpeg || asset.primaryKind == .raw ? Color.orange : Color.white.opacity(0.85))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            (asset.isPairedRawAndJpeg || asset.primaryKind == .raw ? Color.orange : Color.white)
                                .opacity(0.18),
                            in: Capsule()
                        )

                    if viewModel.currentHasEdits && !viewModel.isEditing {
                        Text(viewModel.isPeekingOriginal ? s.t("Оригинал", "Original") : s.editEditedBadge)
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .foregroundStyle(viewModel.isPeekingOriginal ? Color.white.opacity(0.9) : Color(red: 0.40, green: 0.78, blue: 1.0))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                (viewModel.isPeekingOriginal ? Color.white : Color(red: 0.35, green: 0.72, blue: 1.0)).opacity(0.18),
                                in: Capsule()
                            )
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Center: culling flags, counter, dimensions & coach status
            HStack(spacing: 8) {
                Button {
                    viewModel.togglePickCurrent()
                } label: {
                    Image(systemName: viewModel.currentFlag == .pick ? "star.fill" : "star")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(viewModel.currentFlag == .pick ? Color(red: 0.22, green: 0.85, blue: 0.48) : Color.white.opacity(0.75))
                        .frame(width: 26, height: 24)
                        .background(
                            viewModel.currentFlag == .pick
                                ? Color(red: 0.22, green: 0.85, blue: 0.48).opacity(0.22)
                                : Color.white.opacity(0.08),
                            in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                        )
                }
                .buttonStyle(.plain)
                .help(s.pickButtonHelp(isPicked: viewModel.currentFlag == .pick))

                Button {
                    viewModel.toggleRejectCurrent()
                } label: {
                    Image(systemName: viewModel.currentFlag == .reject ? "xmark.circle.fill" : "xmark.circle")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(viewModel.currentFlag == .reject ? Color(red: 1.0, green: 0.34, blue: 0.30) : Color.white.opacity(0.75))
                        .frame(width: 26, height: 24)
                        .background(
                            viewModel.currentFlag == .reject
                                ? Color(red: 1.0, green: 0.30, blue: 0.26).opacity(0.22)
                                : Color.white.opacity(0.08),
                            in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                        )
                }
                .buttonStyle(.plain)
                .help(s.rejectButtonHelp(isRejected: viewModel.currentFlag == .reject))

                Text(viewModel.counterText)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.92))

                if let dimensions = viewModel.dimensionsText {
                    ViewThatFits(in: .horizontal) {
                        Text(dimensions)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.62))
                            .fixedSize()
                        EmptyView()
                    }
                }

                if let report = viewModel.currentCoachReport, report.hasMetadata || !report.findings.isEmpty {
                    CoachStatusPill(report: report, strings: s) {
                        withAnimation(.easeOut(duration: 0.18)) {
                            viewModel.revealWidget(.photoCoach)
                        }
                    }
                }

                if viewModel.activeAICoachCount > 0 {
                    Button {
                        withAnimation(.easeOut(duration: 0.18)) {
                            viewModel.selectFirstAnalyzingAIAsset()
                        }
                    } label: {
                        HStack(spacing: 5) {
                            AISpinnerRing(size: 10, lineWidth: 1.6, color: Color(red: 0.80, green: 0.70, blue: 1.0))
                            Text(viewModel.activeAICoachCount == 1 ? "AI" : "AI ×\(viewModel.activeAICoachCount)")
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.95))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(Color(red: 0.56, green: 0.40, blue: 0.96).opacity(0.28), in: Capsule())
                        .overlay(
                            Capsule()
                                .strokeBorder(Color(red: 0.66, green: 0.52, blue: 1.0).opacity(0.55), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .help(s.aiCoachActiveProgressHelp(count: viewModel.activeAICoachCount))
                }
            }
            .layoutPriority(1)

            // Right: zoom, overlays, edit, layout & overflow menu
            HStack(spacing: 5) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        viewModel.toggleFitAndActualSize()
                    }
                } label: {
                    Text(viewModel.zoomDisplayText)
                        .font(.system(size: 11.2, weight: .semibold, design: .monospaced))
                        .foregroundStyle(viewModel.isZoomed ? .black : .white.opacity(0.92))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            viewModel.isZoomed ? Color.white : Color.white.opacity(0.12),
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
                .help(s.zoomButtonHelp)

                HUDIconButton(systemName: "viewfinder.circle", help: s.faceZoomButtonHelp) {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        viewModel.zoomToPrimarySubject()
                    }
                }

                HUDDivider()

                HUDIconButton(
                    systemName: "person.crop.rectangle",
                    isActive: viewModel.isVisionOverlayVisible,
                    help: s.visionOverlayHelp(isVisible: viewModel.isVisionOverlayVisible)
                ) {
                    viewModel.toggleVisionOverlay()
                }

                HUDIconButton(
                    systemName: "sun.max.trianglebadge.exclamationmark",
                    isActive: viewModel.isZebraOverlayVisible,
                    help: s.zebraOverlayHelp(isVisible: viewModel.isZebraOverlayVisible)
                ) {
                    viewModel.toggleZebraOverlay()
                }

                HUDIconButton(
                    systemName: "grid",
                    isActive: viewModel.isGridOverlayVisible,
                    help: s.gridOverlayHelp(isVisible: viewModel.isGridOverlayVisible)
                ) {
                    viewModel.toggleGridOverlay()
                }

                HUDDivider()

                HUDIconButton(
                    systemName: "crop.rotate",
                    isActive: viewModel.isEditing,
                    help: s.editButtonHelp(isEditing: viewModel.isEditing)
                ) {
                    withAnimation(.easeOut(duration: 0.18)) {
                        viewModel.toggleEditMode()
                    }
                }

                if viewModel.currentHasEdits || viewModel.isEditing {
                    HUDIconButton(
                        systemName: viewModel.isPeekingOriginal ? "eye.fill" : "eye",
                        isActive: viewModel.isPeekingOriginal,
                        help: s.peekOriginalButtonHelp
                    ) {
                        viewModel.isPeekingOriginal.toggle()
                    }
                }

                HUDDivider()

                HUDIconButton(
                    systemName: "film",
                    isActive: viewModel.isFilmstripVisible,
                    help: s.filmstripHelp(isVisible: viewModel.isFilmstripVisible)
                ) {
                    withAnimation(.easeOut(duration: 0.18)) {
                        viewModel.toggleFilmstrip()
                    }
                }

                HUDIconButton(
                    systemName: "sidebar.right",
                    isActive: viewModel.isEffectiveRightSidebarVisible && !viewModel.isEditing,
                    help: s.inspectorHelp(isVisible: viewModel.isEffectiveRightSidebarVisible)
                ) {
                    withAnimation(.easeOut(duration: 0.18)) {
                        viewModel.toggleRightSidebar()
                    }
                }

                HUDIconButton(
                    systemName: "uiwindow.split.2x1",
                    isActive: viewModel.isShowingLayoutPopover,
                    help: s.layoutPopoverButtonHelp
                ) {
                    viewModel.isShowingLayoutPopover.toggle()
                }
                .popover(isPresented: $viewModel.isShowingLayoutPopover, arrowEdge: .bottom) {
                    WorkspaceLayoutPopoverView(viewModel: viewModel)
                }

                Menu {
                    Button {
                        viewModel.toggleSessionSummary()
                    } label: {
                        Label(s.menuSessionSummary, systemImage: "chart.bar.doc.horizontal")
                    }

                    Button {
                        withAnimation(.easeOut(duration: 0.18)) {
                            viewModel.toggleCleanMode()
                        }
                    } label: {
                        Label(s.menuCleanMode(viewModel.isCleanMode), systemImage: "eye.slash")
                    }

                    Button {
                        viewModel.toggleFullscreen()
                    } label: {
                        Label(s.fullscreenHelp, systemImage: "arrow.up.left.and.arrow.down.right")
                    }

                    Divider()

                    Menu(s.languageMenuTitle) {
                        ForEach(AppLanguage.allCases, id: \.self) { lang in
                            Button {
                                viewModel.setAppLanguage(lang)
                            } label: {
                                if viewModel.appLanguage == lang {
                                    Label(lang.displayName(in: s.language), systemImage: "checkmark")
                                } else {
                                    Text(lang.displayName(in: s.language))
                                }
                            }
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 28, height: 24)
                        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help(s.moreMenuHelp)
            }
            .fixedSize(horizontal: true, vertical: false)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(.white.opacity(0.14), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.4), radius: 14, y: 4)
        .padding(.horizontal, 14)
        .padding(.top, 10)
    }
}

struct CleanModePill: View {
    @Bindable var viewModel: ViewerViewModel

    var body: some View {
        HStack(spacing: 10) {
            if viewModel.currentFlag == .pick {
                Image(systemName: "star.fill")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color(red: 0.22, green: 0.85, blue: 0.48))
            } else if viewModel.currentFlag == .reject {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color(red: 1.0, green: 0.34, blue: 0.30))
            }

            if let report = viewModel.currentCoachReport, report.hasMetadata || !report.findings.isEmpty {
                Circle()
                    .fill(coachStatusColor(for: report))
                    .frame(width: 7, height: 7)
            }

            if let asset = viewModel.currentAsset {
                Text(asset.displayName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Text(asset.badgeLabel)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.orange)
            }

            if let exposureLine = viewModel.currentMetadata?.compactExposureLine {
                Text("•")
                    .foregroundStyle(.white.opacity(0.3))
                Text(exposureLine)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.92))
            }

            if let dimensions = viewModel.dimensionsText {
                Text("•")
                    .foregroundStyle(.white.opacity(0.3))
                Text(dimensions)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.72))
            }

            Text("•")
                .foregroundStyle(.white.opacity(0.3))

            Text(viewModel.counterText)
                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.9))

            Text("•")
                .foregroundStyle(.white.opacity(0.3))

            Text(viewModel.zoomDisplayText)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.white.opacity(0.78))

            Text("Tab")
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.55))
                .padding(.horizontal, 5)
                .padding(.vertical, 1.5)
                .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(.white.opacity(0.14), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 12, y: 4)
        .padding(.bottom, 16)
    }
}

struct WelcomeEmptyView: View {
    @Bindable var viewModel: ViewerViewModel

    var body: some View {
        let s = viewModel.strings
        let k = s.keys

        ZStack(alignment: .topTrailing) {
            VStack(spacing: 24) {
                VStack(spacing: 10) {
                    AppBrandIconView()

                    Text("PhotoViewer")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(.white)

                    Text(viewModel.statusMessage ?? s.welcomeSubtitle)
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.65))
                        .multilineTextAlignment(.center)
                }

                if viewModel.isScanningFolder {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.white.opacity(0.8))
                        Text(s.scanningFolders)
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                } else {
                    Button {
                        viewModel.presentOpenPanel()
                    } label: {
                        Label(s.welcomeOpenButton, systemImage: "folder.badge.plus")
                            .font(.system(size: 14, weight: .semibold))
                            .padding(.horizontal, 20)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .help(s.openButtonHelp)
                }

                VStack(spacing: 8) {
                    HStack(spacing: 18) {
                        ShortcutBadge(keys: "← →", label: s.badgeNavigate)
                        ShortcutBadge(keys: "\(k.z) / \(s.doubleClickShort)", label: s.badgeZoom)
                        ShortcutBadge(keys: k.c, label: s.badgeCoachPanel)
                        ShortcutBadge(keys: k.i, label: s.badgeInspector)
                        ShortcutBadge(keys: k.j, label: s.badgeZebra)
                        ShortcutBadge(keys: k.g, label: s.badgeGrid)
                    }
                    HStack(spacing: 18) {
                        ShortcutBadge(keys: "\(k.p) / \(k.x)", label: s.badgeCull)
                        ShortcutBadge(keys: k.f, label: s.badgeFace)
                        ShortcutBadge(keys: k.v, label: s.badgeVision)
                        ShortcutBadge(keys: k.a, label: s.badgeAICoach)
                        ShortcutBadge(keys: k.e, label: s.badgeEdit)
                        ShortcutBadge(keys: k.t, label: s.badgeFilmstrip)
                        ShortcutBadge(keys: "Tab", label: s.badgeClean)
                    }
                }
                .padding(.top, 8)
            }
            .padding(36)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            LanguageMenuButton(viewModel: viewModel)
                .padding(18)
        }
        .background(Color.black)
    }
}

private struct AppBrandIconView: View {
    private static let bundledIcon: NSImage? = Bundle.main
        .url(forResource: "AppIcon", withExtension: "icns")
        .flatMap { NSImage(contentsOf: $0) }

    var body: some View {
        if let icon = Self.bundledIcon {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: 96, height: 96)
        } else {
            Image(systemName: "camera.aperture")
                .font(.system(size: 52, weight: .light))
                .foregroundStyle(.white.opacity(0.85))
        }
    }
}

struct ToastBannerView: View {
    let toast: ToastNotification
    let strings: AppStrings
    let onReveal: (URL) -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: toast.icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(toast.isWarning ? Color.orange : Color(red: 0.22, green: 0.85, blue: 0.48))

            Text(toast.text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white)

            if let revealURL = toast.revealURL {
                Button(strings.revealInFinder) {
                    onReveal(revealURL)
                    onDismiss()
                }
                .font(.system(size: 11, weight: .semibold))
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help(strings.revealInFinderHelp)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(.white.opacity(0.16), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 14, y: 5)
    }
}

private struct LanguageMenuButton: View {
    @Bindable var viewModel: ViewerViewModel

    var body: some View {
        let s = viewModel.strings

        Menu {
            ForEach(AppLanguage.allCases, id: \.self) { lang in
                Button {
                    viewModel.setAppLanguage(lang)
                } label: {
                    if viewModel.appLanguage == lang {
                        Label(lang.displayName(in: s.language), systemImage: "checkmark")
                    } else {
                        Text(lang.displayName(in: s.language))
                    }
                }
            }
        } label: {
            Text(s.language.shortCode)
                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.9))
                .frame(width: 28, height: 24)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(s.languageButtonHelp)
    }
}

private struct CoachStatusPill: View {
    let report: PhotoCoachReport
    let strings: AppStrings
    let action: () -> Void

    private var color: Color {
        coachStatusColor(for: report)
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Circle()
                    .fill(color)
                    .frame(width: 6.5, height: 6.5)

                Text(strings.coachStatusLabel(for: report))
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.94))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.18), in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(color.opacity(0.38), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .help(strings.coachStatusHelp(for: report))
    }
}

private func coachStatusColor(for report: PhotoCoachReport) -> Color {
    if report.actionableFindingsCount == 0 {
        return Color(red: 0.22, green: 0.82, blue: 0.45)
    }
    return report.overallSeverity == .critical
        ? Color(red: 1.0, green: 0.30, blue: 0.26)
        : Color(red: 1.0, green: 0.68, blue: 0.20)
}

private struct HUDDivider: View {
    var body: some View {
        Rectangle()
            .fill(.white.opacity(0.14))
            .frame(width: 1, height: 16)
            .padding(.horizontal, 2)
    }
}

private struct HUDIconButton: View {
    let systemName: String
    var isActive: Bool = false
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(isActive ? Color.accentColor : Color.white.opacity(0.85))
                .frame(width: 28, height: 24)
                .background(
                    isActive ? Color.accentColor.opacity(0.2) : Color.white.opacity(0.08),
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

private struct ShortcutBadge: View {
    let keys: String
    let label: String

    var body: some View {
        HStack(spacing: 6) {
            Text(keys)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(.white.opacity(0.55))
        }
    }
}
