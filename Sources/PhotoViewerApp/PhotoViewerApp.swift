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
                .frame(minWidth: 720, minHeight: 480)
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

                Button(s.menuInspector(viewModel.isInspectorVisible)) {
                    withAnimation(.easeOut(duration: 0.18)) {
                        viewModel.toggleInspector()
                    }
                }
                .keyboardShortcut("i", modifiers: .command)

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

                Button(s.menuCleanMode(viewModel.isCleanMode)) {
                    withAnimation(.easeOut(duration: 0.18)) {
                        viewModel.toggleCleanMode()
                    }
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
                .disabled(!viewModel.hasAssets)

                Button(s.menuTrashRejects) {
                    viewModel.requestTrashRejected()
                }
                .keyboardShortcut(.delete, modifiers: [.command, .shift])
                .disabled(viewModel.rejectsCount == 0)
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

        ZStack {
            Color.black.ignoresSafeArea()

            if viewModel.hasAssets {
                PhotoCanvasView(viewModel: viewModel)

                VStack(spacing: 0) {
                    if !viewModel.isCleanMode {
                        TopHUDBar(viewModel: viewModel)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }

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
                        .padding(.top, 10)
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    HStack(spacing: 0) {
                        Spacer(minLength: 0)

                        if !viewModel.isCleanMode && viewModel.isEditing {
                            EditPanelView(viewModel: viewModel)
                                .padding(.trailing, 18)
                                .padding(.vertical, 12)
                                .transition(.move(edge: .trailing).combined(with: .opacity))
                        } else if !viewModel.isCleanMode && viewModel.isInspectorVisible {
                            InspectorPanelView(viewModel: viewModel)
                                .padding(.trailing, 18)
                                .padding(.vertical, 12)
                                .transition(.move(edge: .trailing).combined(with: .opacity))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if viewModel.isCleanMode {
                        CleanModePill(viewModel: viewModel)
                            .transition(.opacity)
                    } else if viewModel.isFilmstripVisible {
                        FilmstripView(viewModel: viewModel)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(.easeOut(duration: 0.18), value: viewModel.isCleanMode)
                .animation(.easeOut(duration: 0.18), value: viewModel.isFilmstripVisible)
                .animation(.easeOut(duration: 0.18), value: viewModel.isInspectorVisible)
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
        .confirmationDialog(
            s.dialogTrashRejectsTitle,
            isPresented: $viewModel.isConfirmTrashRejectsPresented,
            titleVisibility: .visible
        ) {
            Button("\(s.dialogMoveToTrash) (\(viewModel.rejectedFilesTotalCount))", role: .destructive) {
                viewModel.confirmTrashRejected()
            }
            Button(s.dialogCancel, role: .cancel) {}
        } message: {
            Text(
                s.t(
                    "Будет перемещено кадров: \(viewModel.rejectsCount) (файлов с учётом пар RAW+JPEG: \(viewModel.rejectedFilesTotalCount)). Их можно будет восстановить из Корзины macOS.",
                    "Photos to trash: \(viewModel.rejectsCount) (files including RAW+JPEG pairs: \(viewModel.rejectedFilesTotalCount)). You can restore them from macOS Trash."
                )
            )
        }
        .confirmationDialog(
            s.dialogTrashCurrentTitle,
            isPresented: $viewModel.isConfirmTrashCurrentPresented,
            titleVisibility: .visible
        ) {
            Button(s.dialogMoveToTrash, role: .destructive) {
                viewModel.confirmTrashCurrent()
            }
            Button(s.dialogCancel, role: .cancel) {}
        } message: {
            if let asset = viewModel.currentAsset {
                Text(
                    s.t(
                        "«\(asset.displayName)» (файлов: \(asset.allFileURLs.count)) будет перемещён в Корзину macOS.",
                        "“\(asset.displayName)” (files: \(asset.allFileURLs.count)) will be moved to macOS Trash."
                    )
                )
            } else {
                Text(s.t("Кадр будет перемещён в Корзину macOS.", "The photo will be moved to macOS Trash."))
            }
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
        }
    }
}
