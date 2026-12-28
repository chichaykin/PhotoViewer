import SwiftUI
import UniformTypeIdentifiers

@main
struct PhotoViewerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var viewModel = ViewerViewModel()

    var body: some Scene {
        WindowGroup {
            ViewerRootView(viewModel: viewModel)
                .preferredColorScheme(.dark)
                .frame(minWidth: 720, minHeight: 480)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 800)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Открыть фото или папку…") {
                    viewModel.presentOpenPanel()
                }
                .keyboardShortcut("o", modifiers: .command)
            }

            CommandMenu("Вид") {
                Button("Вписать в экран") {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        viewModel.resetZoom()
                    }
                }
                .keyboardShortcut("0", modifiers: .command)

                Button("Масштаб 100%") {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        viewModel.zoomToActualSize()
                    }
                }
                .keyboardShortcut("1", modifiers: .command)

                Divider()

                Button(viewModel.isInspectorVisible ? "Скрыть инспектор EXIF" : "Показать инспектор EXIF") {
                    withAnimation(.easeOut(duration: 0.18)) {
                        viewModel.toggleInspector()
                    }
                }
                .keyboardShortcut("i", modifiers: .command)

                Button(viewModel.isZebraOverlayVisible ? "Скрыть подсветку пересветов" : "Подсветка пересветов и теней") {
                    viewModel.toggleZebraOverlay()
                }
                .keyboardShortcut("j", modifiers: .command)

                Button(viewModel.isGridOverlayVisible ? "Скрыть сетку третей" : "Показать сетку третей") {
                    viewModel.toggleGridOverlay()
                }
                .keyboardShortcut("g", modifiers: .command)

                Divider()

                Button("Зум 100% на лицо / объект") {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        viewModel.zoomToPrimarySubject()
                    }
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])

                Button(viewModel.isVisionOverlayVisible ? "Скрыть рамки и горизонт" : "Показать рамки и горизонт") {
                    viewModel.toggleVisionOverlay()
                }
                .keyboardShortcut("v", modifiers: [.command, .shift])

                Button("Итоги съёмки…") {
                    viewModel.isSessionSummaryPresented = true
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])

                Divider()

                Button(viewModel.isFilmstripVisible ? "Скрыть ленту миниатюр" : "Показать ленту миниатюр") {
                    withAnimation(.easeOut(duration: 0.18)) {
                        viewModel.toggleFilmstrip()
                    }
                }
                .keyboardShortcut("t", modifiers: .command)

                Button(viewModel.isCleanMode ? "Выйти из чистого экрана" : "Чистый экран") {
                    withAnimation(.easeOut(duration: 0.18)) {
                        viewModel.toggleCleanMode()
                    }
                }
            }

            CommandMenu("Отбор") {
                Button("Отметить «Лучшее» (P)") {
                    viewModel.togglePickCurrent()
                }
                .disabled(!viewModel.hasAssets)

                Button("Отметить «Брак» (X)") {
                    viewModel.toggleRejectCurrent()
                }
                .disabled(!viewModel.hasAssets)

                Button("Снять метку (U)") {
                    viewModel.clearFlagCurrent()
                }
                .disabled(!viewModel.hasAssets || viewModel.currentFlag == .unflagged)

                Divider()

                Button("Скопировать лучшие в Selected/…") {
                    viewModel.exportPickedAssetsToSelected()
                }
                .keyboardShortcut("e", modifiers: .command)
                .disabled(viewModel.picksCount == 0)

                Divider()

                Button("Удалить текущий кадр в Корзину…") {
                    viewModel.requestTrashCurrent()
                }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(!viewModel.hasAssets)

                Button("Удалить отмеченный брак в Корзину…") {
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

                        if !viewModel.isCleanMode && viewModel.isInspectorVisible {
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
            "Переместить отмеченный брак в Корзину?",
            isPresented: $viewModel.isConfirmTrashRejectsPresented,
            titleVisibility: .visible
        ) {
            Button("В Корзину (\(viewModel.rejectedFilesTotalCount) ф.)", role: .destructive) {
                viewModel.confirmTrashRejected()
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Будет перемещено кадров: \(viewModel.rejectsCount) (файлов с учётом пар RAW+JPEG: \(viewModel.rejectedFilesTotalCount)). Их можно будет восстановить из Корзины macOS.")
        }
        .confirmationDialog(
            "Переместить текущий кадр в Корзину?",
            isPresented: $viewModel.isConfirmTrashCurrentPresented,
            titleVisibility: .visible
        ) {
            Button("В Корзину", role: .destructive) {
                viewModel.confirmTrashCurrent()
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            if let asset = viewModel.currentAsset {
                Text("«\(asset.displayName)» (файлов: \(asset.allFileURLs.count)) будет перемещён в Корзину macOS.")
            } else {
                Text("Кадр будет перемещён в Корзину macOS.")
            }
        }
        .onAppear {
            keyboardMonitor.start { event in
                viewModel.handleKeyEvent(event)
            }
            handleInitialArgumentsAndPendingURLs()
        }
        .onDisappear {
            keyboardMonitor.stop()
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
