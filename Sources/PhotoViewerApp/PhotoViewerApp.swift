import PhotoCoachCore
import SwiftUI
import UniformTypeIdentifiers

@main
struct PhotoViewerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var viewModel = ViewerViewModel()

    var body: some Scene {
        let s = viewModel.strings

        WindowGroup {
            ViewerRootView(viewModel: viewModel)
                .preferredColorScheme(.dark)
                .frame(minWidth: 860, minHeight: 520)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 800)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(s.menuOpen) {
                    viewModel.presentOpenPanel()
                }
                .keyboardShortcut("o", modifiers: .command)
            }

            CommandMenu(s.menuView) {
                Button(s.menuFit) {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        viewModel.resetZoom()
                    }
                }
                .keyboardShortcut("0", modifiers: .command)

                Button(s.menuActualSize) {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        viewModel.zoomToActualSize()
                    }
                }
                .keyboardShortcut("1", modifiers: .command)

                Divider()

                Button(s.menuLeftSidebar(viewModel.isEffectiveLeftSidebarVisible)) {
                    withAnimation(.easeOut(duration: 0.18)) {
                        viewModel.toggleLeftSidebar()
                    }
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .disabled(!viewModel.hasAssets)

                Button(s.menuInspector(viewModel.isEffectiveRightSidebarVisible)) {
                    withAnimation(.easeOut(duration: 0.18)) {
                        viewModel.toggleRightSidebar()
                    }
                }
                .keyboardShortcut("i", modifiers: .command)
                .disabled(!viewModel.hasAssets)

                Menu(s.menuLayoutSubmenu) {
                    ForEach(WorkspaceLayoutPreset.allCases, id: \.self) { preset in
                        Button {
                            withAnimation(.easeOut(duration: 0.18)) {
                                viewModel.applyLayoutPreset(preset)
                            }
                        } label: {
                            if viewModel.workspaceLayout == WorkspaceLayoutConfig.preset(preset) {
                                Label(preset.localizedName(in: s.language), systemImage: "checkmark")
                            } else {
                                Text(preset.localizedName(in: s.language))
                            }
                        }
                    }

                    Divider()

                    Button(s.menuCustomizeLayout) {
                        viewModel.openLayoutCustomization()
                    }

                    Button(s.layoutResetDefault) {
                        withAnimation(.easeOut(duration: 0.18)) {
                            viewModel.resetWorkspaceLayout()
                        }
                    }
                }
                .disabled(!viewModel.hasAssets)

                Button(s.menuZebra(viewModel.isZebraOverlayVisible)) {
                    viewModel.toggleZebraOverlay()
                }
                .keyboardShortcut("j", modifiers: .command)

                Button(s.menuGrid(viewModel.isGridOverlayVisible)) {
                    viewModel.toggleGridOverlay()
                }
                .keyboardShortcut("g", modifiers: .command)

                Divider()

                Button(s.menuFaceZoom) {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        viewModel.zoomToPrimarySubject()
                    }
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])

                Button(s.menuVisionOverlay(viewModel.isVisionOverlayVisible)) {
                    viewModel.toggleVisionOverlay()
                }
                .keyboardShortcut("v", modifiers: [.command, .shift])

                Button(s.menuAskAICoach) {
                    viewModel.requestAICoachCritique()
                }
                .keyboardShortcut("a", modifiers: [.command, .shift])
                .disabled(!viewModel.hasAssets)

                Button(s.menuSessionSummary) {
                    viewModel.isSessionSummaryPresented = true
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])

                Divider()

                Button(s.menuFilmstrip(viewModel.isFilmstripVisible)) {
                    withAnimation(.easeOut(duration: 0.18)) {
                        viewModel.toggleFilmstrip()
                    }
                }
                .keyboardShortcut("t", modifiers: .command)
                .disabled(!viewModel.hasAssets)

                Button(s.menuCleanMode(viewModel.isCleanMode)) {
                    withAnimation(.easeOut(duration: 0.18)) {
                        viewModel.toggleCleanMode()
                    }
                }
                .disabled(!viewModel.hasAssets)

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
            }

            CommandMenu(s.menuCulling) {
                Button(s.menuMarkPick) {
                    viewModel.togglePickCurrent()
                }
                .disabled(!viewModel.hasAssets)

                Button(s.menuMarkReject) {
                    viewModel.toggleRejectCurrent()
                }
                .disabled(!viewModel.hasAssets)

                Button(s.menuClearFlag) {
                    viewModel.clearFlagCurrent()
                }
                .disabled(!viewModel.hasAssets || viewModel.currentFlag == .unflagged)

                Divider()

                Button(s.menuExportSelected) {
                    viewModel.exportPickedAssetsToSelected()
                }
                .keyboardShortcut("e", modifiers: .command)
                .disabled(viewModel.picksCount == 0)

                Divider()

                Button(s.menuEditMode(viewModel.isEditing)) {
                    withAnimation(.easeOut(duration: 0.18)) {
                        viewModel.toggleEditMode()
                    }
                }
                .disabled(!viewModel.hasAssets)

                Button(s.menuExportEditedCopy) {
                    viewModel.exportCurrentEditedCopy()
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(!viewModel.hasAssets || (viewModel.isEditing ? viewModel.draftEdit.isIdentity : !viewModel.currentHasEdits))

                Button(s.menuResetEdits) {
                    viewModel.resetCurrentSavedEdit()
                }
                .disabled(!viewModel.hasAssets || (viewModel.isEditing ? viewModel.draftEdit.isIdentity : !viewModel.currentHasEdits))

                Divider()

                Button(s.menuTrashCurrent) {
                    viewModel.requestTrashCurrent()
                }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(!viewModel.hasAssets || viewModel.activeTrashConfirmation != nil || viewModel.isSessionSummaryPresented)

                Button(s.menuTrashRejects) {
                    viewModel.requestTrashRejected()
                }
                .keyboardShortcut(.delete, modifiers: [.command, .shift])
                .disabled(viewModel.rejectsCount == 0 || viewModel.activeTrashConfirmation != nil || viewModel.isSessionSummaryPresented)
            }
        }
    }
}

private struct ViewerRootView: View {
    @Bindable var viewModel: ViewerViewModel
    @State private var keyboardMonitor = KeyboardMonitor()
    @State private var isDropTargeted = false

    var body: some View {
        let s = viewModel.strings

        Group {
            ZStack {
                Color.black.ignoresSafeArea()

                if viewModel.hasAssets {
                    Group {
                        if viewModel.isCleanMode {
                            ZStack(alignment: .bottom) {
                                PhotoCanvasView(viewModel: viewModel)
                                    .ignoresSafeArea()

                                CleanModePill(viewModel: viewModel)
                                    .transition(.opacity)
                            }
                        } else {
                            VStack(spacing: 8) {
                                TopHUDBar(viewModel: viewModel)
                                    .transition(.move(edge: .top).combined(with: .opacity))

                                GeometryReader { rowGeo in
                                    let sidebarWidth: CGFloat = rowGeo.size.width < 1100 ? 272 : 312

                                    HStack(spacing: 0) {
                                        if viewModel.isEffectiveLeftSidebarVisible {
                                            SidebarDockView(side: .left, width: sidebarWidth, viewModel: viewModel)
                                                .padding(.leading, 14)
                                                .padding(.trailing, 10)
                                                .transition(.move(edge: .leading).combined(with: .opacity))
                                        } else {
                                            SidebarEdgeDropTarget(side: .left, viewModel: viewModel)
                                        }

                                        ZStack(alignment: .top) {
                                            PhotoCanvasView(viewModel: viewModel)

                                            if let toast = viewModel.activeToast {
                                                ToastBannerView(
                                                    toast: toast,
                                                    strings: s,
                                                    onReveal: { url in
                                                        viewModel.revealInFinder(url)
                                                    },
                                                    onDismiss: {
                                                        viewModel.dismissToast()
                                                    }
                                                )
                                                .padding(.top, 8)
                                                .transition(.move(edge: .top).combined(with: .opacity))
                                            }
                                        }
                                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                                        if viewModel.isEditing {
                                            EditPanelView(viewModel: viewModel)
                                                .padding(.leading, 10)
                                                .padding(.trailing, 14)
                                                .transition(.move(edge: .trailing).combined(with: .opacity))
                                        } else if viewModel.isEffectiveRightSidebarVisible {
                                            SidebarDockView(side: .right, width: sidebarWidth, viewModel: viewModel)
                                                .padding(.leading, 10)
                                                .padding(.trailing, 14)
                                                .transition(.move(edge: .trailing).combined(with: .opacity))
                                        } else {
                                            SidebarEdgeDropTarget(side: .right, viewModel: viewModel)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                }
                                .frame(maxWidth: .infinity, maxHeight: .infinity)

                                if viewModel.isFilmstripVisible {
                                    FilmstripView(viewModel: viewModel)
                                        .transition(.move(edge: .bottom).combined(with: .opacity))
                                }
                            }
                            .padding(.bottom, 10)
                        }
                    }
                    .animation(.easeOut(duration: 0.18), value: viewModel.isCleanMode)
                    .animation(.easeOut(duration: 0.18), value: viewModel.isFilmstripVisible)
                    .animation(.easeOut(duration: 0.18), value: viewModel.isEffectiveLeftSidebarVisible)
                    .animation(.easeOut(duration: 0.18), value: viewModel.isEffectiveRightSidebarVisible)
                    .animation(.easeOut(duration: 0.18), value: viewModel.isEditing)
                    .animation(.easeOut(duration: 0.18), value: viewModel.activeToast)
                } else {
                    WelcomeEmptyView(viewModel: viewModel)
                }

                if isDropTargeted {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [10, 6]))
                        .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .padding(18)
                        .allowsHitTesting(false)
                }
            }
            .sheet(isPresented: $viewModel.isSessionSummaryPresented) {
                SessionSummaryView(viewModel: viewModel)
            }
        }
        .sheet(item: $viewModel.activeTrashConfirmation) { kind in
            TrashConfirmationDialogView(kind: kind, viewModel: viewModel)
        }
        .onAppear {
            keyboardMonitor.start(
                handler: { event in
                    viewModel.handleKeyEvent(event)
                },
                onFlagsChanged: { flags in
                    viewModel.updateModifierFlags(flags)
                }
            )
            handleInitialArgumentsAndPendingURLs()
        }
        .onDisappear {
            keyboardMonitor.stop()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            viewModel.updateModifierFlags([])
        }
        .onReceive(NotificationCenter.default.publisher(for: .photoViewerOpenURLs)) { notification in
            if let urls = notification.object as? [URL], let first = urls.first {
                AppDelegate.pendingOpenURLs.removeAll()
                viewModel.open(url: first)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                Task { @MainActor in
                    viewModel.open(url: url)
                }
            }
            return true
        }
    }

    private func handleInitialArgumentsAndPendingURLs() {
        if let first = AppDelegate.pendingOpenURLs.first {
            AppDelegate.pendingOpenURLs.removeAll()
            viewModel.open(url: first)
            return
        }

        let args = Array(CommandLine.arguments.dropFirst())
        if let path = args.first(where: { !$0.hasPrefix("-") && FileManager.default.fileExists(atPath: $0) }) {
            viewModel.open(url: URL(fileURLWithPath: path))
            return
        }

        viewModel.restoreLastViewedLocationIfNeeded()
    }
}

private struct TrashConfirmationDialogView: View {
    let kind: TrashConfirmationKind
    @Bindable var viewModel: ViewerViewModel

    var body: some View {
        let s = viewModel.strings

        let title: String = {
            switch kind {
            case .currentPhoto:
                return s.dialogTrashCurrentTitle
            case .rejectedPhotos:
                return s.dialogTrashRejectsTitle
            }
        }()

        let message: String = {
            switch kind {
            case .currentPhoto:
                if let asset = viewModel.currentAsset {
                    return s.t(
                        "«\(asset.displayName)» (файлов: \(asset.allFileURLs.count)) будет перемещён в Корзину macOS.",
                        "“\(asset.displayName)” (files: \(asset.allFileURLs.count)) will be moved to macOS Trash."
                    )
                }
                return s.t("Кадр будет перемещён в Корзину macOS.", "The photo will be moved to macOS Trash.")
            case .rejectedPhotos:
                return s.t(
                    "Будет перемещено кадров: \(viewModel.rejectsCount) (файлов с учётом пар RAW+JPEG: \(viewModel.rejectedFilesTotalCount)). Их можно будет восстановить из Корзины macOS.",
                    "Photos to trash: \(viewModel.rejectsCount) (files including RAW+JPEG pairs: \(viewModel.rejectedFilesTotalCount)). You can restore them from macOS Trash."
                )
            }
        }()

        let confirmLabel: String = {
            switch kind {
            case .currentPhoto:
                return s.dialogMoveToTrash
            case .rejectedPhotos:
                return "\(s.dialogMoveToTrash) (\(viewModel.rejectedFilesTotalCount))"
            }
        }()

        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: "trash.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color(red: 1.0, green: 0.38, blue: 0.34))
                    .frame(width: 40, height: 40)
                    .background(
                        Color(red: 0.90, green: 0.24, blue: 0.22).opacity(0.18),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )

                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(message)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.white.opacity(0.72))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 10) {
                Spacer(minLength: 0)

                Button {
                    viewModel.dismissTrashDialog()
                } label: {
                    Text(s.dialogCancel)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .keyboardShortcut(.cancelAction)
                .help(s.dialogCancelHelp)

                Button {
                    viewModel.confirmTrashDialog(kind)
                } label: {
                    HStack(spacing: 6) {
                        Text(confirmLabel)
                        Text(s.dialogMoveToTrashShortcutHint)
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.85))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.90, green: 0.24, blue: 0.22))
                .controlSize(.large)
                .keyboardShortcut(.space, modifiers: [])
                .help(s.dialogMoveToTrashHelp)
            }
        }
        .padding(20)
        .frame(width: 390)
        .background(Color(red: 0.11, green: 0.11, blue: 0.12))
    }
}
