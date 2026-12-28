import AppKit
import CoreGraphics
import Foundation
import MediaEngine
import Observation
import PhotoCoachCore
import UniformTypeIdentifiers

@MainActor
@Observable
final class ViewerViewModel {
    var folderURL: URL?
    var assets: [PhotoAsset] = []
    var selectedIndex: Int = 0
    var currentDecoded: DecodedImageResult?
    var currentMetadata: PhotoMetadata?
    var currentHistogramResult: HistogramAnalysisResult?
    var currentCoachReport: PhotoCoachReport?
    var cameraProfile: CameraProfile
    var selectedGenre: SceneGenre = .auto
    var isLoadingImage: Bool = false
    var isLoadingHistogram: Bool = false
    var isFilmstripVisible: Bool = true
    var isInspectorVisible: Bool = true
    var isZebraOverlayVisible: Bool = false
    var isGridOverlayVisible: Bool = false
    var isCleanMode: Bool = false
    var histogramChannel: HistogramChannel = .all
    var statusMessage: String?

    // Zoom & pan state (single source of truth for both gestures and keyboard commands)
    var zoomScale: CGFloat = 1.0
    var panOffset: CGSize = .zero
    var viewportSize: CGSize = .zero
    var backingScaleFactor: CGFloat = 2.0

    let cache = ImagePrefetchCache()
    let analysisCache = PhotoAnalysisCache()
    private let coachEngine = ExposureCoachEngine()
    private static let cameraProfileDefaultsKey = "PhotoViewer.cameraProfile"
    private var loadTask: Task<Void, Never>?
    private var metadataTask: Task<Void, Never>?
    private var histogramTask: Task<Void, Never>?

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.cameraProfileDefaultsKey),
           let decoded = try? JSONDecoder().decode(CameraProfile.self, from: data) {
            self.cameraProfile = decoded
        } else {
            self.cameraProfile = CameraProfile()
        }
    }

    func updateCameraProfile(_ profile: CameraProfile) {
        cameraProfile = profile
        if let data = try? JSONEncoder().encode(profile) {
            UserDefaults.standard.set(data, forKey: Self.cameraProfileDefaultsKey)
        }
        recomputeCoachReport()
    }

    func setGenre(_ genre: SceneGenre) {
        guard selectedGenre != genre else { return }
        selectedGenre = genre
        recomputeCoachReport()
    }

    func recomputeCoachReport() {
        guard currentMetadata != nil || currentHistogramResult != nil else {
            currentCoachReport = nil
            return
        }
        currentCoachReport = coachEngine.analyze(
            metadata: currentMetadata ?? PhotoMetadata(),
            histogram: currentHistogramResult?.histogram,
            profile: cameraProfile,
            genre: selectedGenre
        )
    }

    var currentAsset: PhotoAsset? {
        guard assets.indices.contains(selectedIndex) else { return nil }
        return assets[selectedIndex]
    }

    var hasAssets: Bool {
        !assets.isEmpty
    }

    var isZoomed: Bool {
        zoomScale > 1.01
    }

    var counterText: String {
        guard hasAssets else { return "0 / 0" }
        return "\(selectedIndex + 1) / \(assets.count)"
    }

    var dimensionsText: String? {
        if let decoded = currentDecoded {
            let width = Int(decoded.pixelSize.width.rounded())
            let height = Int(decoded.pixelSize.height.rounded())
            if width > 0 && height > 0 {
                return "\(width) × \(height)"
            }
        }
        if let w = currentMetadata?.pixelWidth, let h = currentMetadata?.pixelHeight, w > 0, h > 0 {
            return "\(w) × \(h)"
        }
        return nil
    }

    var fitSize: CGSize {
        guard let decoded = currentDecoded,
              viewportSize.width > 0,
              viewportSize.height > 0,
              decoded.image.width > 0,
              decoded.image.height > 0 else {
            return viewportSize
        }
        let imageWidth = CGFloat(decoded.image.width)
        let imageHeight = CGFloat(decoded.image.height)
        let widthRatio = viewportSize.width / imageWidth
        let heightRatio = viewportSize.height / imageHeight
        let scale = min(widthRatio, heightRatio)
        return CGSize(width: imageWidth * scale, height: imageHeight * scale)
    }

    /// Scale multiplier relative to aspect-fit size where 1 image pixel equals 1 physical screen pixel.
    var actualSizeScale: CGFloat {
        guard let decoded = currentDecoded, fitSize.width > 0 else { return 1.0 }
        let scaleFactor = max(1.0, backingScaleFactor)
        let oneToOneWidthInPoints = CGFloat(decoded.image.width) / scaleFactor
        return max(1.0, oneToOneWidthInPoints / fitSize.width)
    }

    var maxZoomScale: CGFloat {
        max(actualSizeScale * 2.0, 4.0)
    }

    var zoomDisplayText: String {
        guard zoomScale > 1.01 else { return "Вписано" }
        if abs(zoomScale - actualSizeScale) <= 0.05 {
            return "100%"
        }
        let percent = (zoomScale / actualSizeScale) * 100.0
        return "\(Int(percent.rounded()))%"
    }

    func open(url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }

        do {
            let result = try FolderScanner.scan(opening: url)
            loadTask?.cancel()
            loadTask = nil
            metadataTask?.cancel()
            metadataTask = nil
            histogramTask?.cancel()
            histogramTask = nil

            folderURL = result.folderURL
            assets = result.assets
            currentDecoded = nil
            currentMetadata = nil
            currentHistogramResult = nil
            currentCoachReport = nil
            isLoadingHistogram = false
            resetZoom(animated: false)

            Task {
                await cache.clear()
                await analysisCache.clear()
                guard !result.assets.isEmpty else {
                    statusMessage = "В папке «\(result.folderURL.lastPathComponent)» нет поддерживаемых фотографий."
                    return
                }
                statusMessage = nil

                let initialIndex = result.initialSelectionID.flatMap { id in
                    result.assets.firstIndex(where: { $0.id == id })
                } ?? 0
                select(index: initialIndex, forceReload: true)
            }
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    func presentOpenPanel() {
        let panel = NSOpenPanel()
        panel.title = "Открыть фото или папку"
        panel.prompt = "Открыть"
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.resolvesAliases = true

        var allowedTypes: [UTType] = [.image, .folder]
        for ext in SupportedImageFormats.rawExtensions {
            if let type = UTType(filenameExtension: ext) {
                allowedTypes.append(type)
            }
        }
        panel.allowedContentTypes = allowedTypes

        if panel.runModal() == .OK, let url = panel.url {
            open(url: url)
        }
    }

    func select(index: Int, forceReload: Bool = false) {
        guard !assets.isEmpty else { return }
        let clamped = min(max(index, 0), assets.count - 1)
        if !forceReload && clamped == selectedIndex && currentDecoded != nil {
            return
        }

        selectedIndex = clamped
        resetZoom(animated: false)
        loadTask?.cancel()
        metadataTask?.cancel()
        histogramTask?.cancel()
        currentMetadata = nil
        currentHistogramResult = nil
        currentCoachReport = nil
        isLoadingHistogram = false

        let asset = assets[clamped]
        let expectedIndex = clamped
        let expectedID = asset.id
        let snapshotAssets = assets

        metadataTask = Task { [weak self] in
            guard let self else { return }
            let metadata = await self.analysisCache.metadata(for: asset)
            guard !Task.isCancelled, self.selectedIndex == expectedIndex else { return }
            self.currentMetadata = metadata
            self.recomputeCoachReport()
        }

        isLoadingImage = true
        loadTask = Task { [weak self] in
            guard let self else { return }

            if let cached = await self.cache.cachedFullImage(for: expectedID) {
                guard !Task.isCancelled, self.selectedIndex == expectedIndex else { return }
                self.currentDecoded = cached
                self.isLoadingImage = false
                self.startHistogramAnalysis(assetID: expectedID, image: cached.image, expectedIndex: expectedIndex)
                await self.cache.prefetch(around: expectedIndex, in: snapshotAssets, radius: 2)
                return
            }

            let decoded = await self.cache.fullImage(for: asset)
            guard !Task.isCancelled, self.selectedIndex == expectedIndex else { return }
            self.currentDecoded = decoded
            self.isLoadingImage = false
            if let decoded {
                self.statusMessage = nil
                self.startHistogramAnalysis(assetID: expectedID, image: decoded.image, expectedIndex: expectedIndex)
            } else {
                self.statusMessage = "Не удалось декодировать «\(asset.displayName)»."
            }
            await self.cache.prefetch(around: expectedIndex, in: snapshotAssets, radius: 2)
        }
    }

    private func startHistogramAnalysis(assetID: String, image: CGImage, expectedIndex: Int) {
        histogramTask?.cancel()
        isLoadingHistogram = true
        histogramTask = Task { [weak self] in
            guard let self else { return }
            if let cached = await self.analysisCache.cachedHistogram(for: assetID) {
                guard !Task.isCancelled, self.selectedIndex == expectedIndex else { return }
                self.currentHistogramResult = cached
                self.isLoadingHistogram = false
                self.recomputeCoachReport()
                return
            }
            let result = await self.analysisCache.histogram(for: assetID, image: image)
            guard !Task.isCancelled, self.selectedIndex == expectedIndex else { return }
            self.currentHistogramResult = result
            self.isLoadingHistogram = false
            self.recomputeCoachReport()
        }
    }

    func selectNext() {
        guard hasAssets, selectedIndex + 1 < assets.count else { return }
        select(index: selectedIndex + 1)
    }

    func selectPrevious() {
        guard hasAssets, selectedIndex > 0 else { return }
        select(index: selectedIndex - 1)
    }

    func selectFirst() {
        guard hasAssets else { return }
        select(index: 0)
    }

    func selectLast() {
        guard hasAssets else { return }
        select(index: assets.count - 1)
    }

    func thumbnail(for asset: PhotoAsset) async -> CGImage? {
        await cache.thumbnail(for: asset)
    }

    func toggleFilmstrip() {
        isFilmstripVisible.toggle()
    }

    func toggleInspector() {
        isInspectorVisible.toggle()
    }

    func toggleZebraOverlay() {
        isZebraOverlayVisible.toggle()
    }

    func toggleGridOverlay() {
        isGridOverlayVisible.toggle()
    }

    func toggleCleanMode() {
        isCleanMode.toggle()
    }

    func toggleFullscreen() {
        NSApp.keyWindow?.toggleFullScreen(nil)
    }

    func resetZoom(animated: Bool = true) {
        if animated {
            zoomScale = 1.0
            panOffset = .zero
        } else {
            zoomScale = 1.0
            panOffset = .zero
        }
    }

    func zoomToActualSize(anchorInViewport: CGPoint? = nil) {
        let targetScale = actualSizeScale
        guard targetScale > 1.01 else {
            zoomScale = 1.0
            panOffset = .zero
            return
        }

        if let anchor = anchorInViewport, viewportSize.width > 0, viewportSize.height > 0 {
            let center = CGPoint(x: viewportSize.width / 2.0, y: viewportSize.height / 2.0)
            let dx = anchor.x - center.x
            let dy = anchor.y - center.y
            let ratio = targetScale / max(1.0, zoomScale)
            let rawOffset = CGSize(
                width: (panOffset.width - dx) * ratio + dx,
                height: (panOffset.height - dy) * ratio + dy
            )
            zoomScale = targetScale
            panOffset = clampedPanOffset(rawOffset, forScale: targetScale)
        } else {
            zoomScale = targetScale
            panOffset = clampedPanOffset(panOffset, forScale: targetScale)
        }
    }

    func toggleFitAndActualSize(anchorInViewport: CGPoint? = nil) {
        if isZoomed {
            resetZoom(animated: true)
        } else {
            zoomToActualSize(anchorInViewport: anchorInViewport)
        }
    }

    func zoomIn() {
        let next = min(maxZoomScale, zoomScale * 1.4)
        zoomScale = next
        panOffset = clampedPanOffset(panOffset, forScale: next)
    }

    func zoomOut() {
        let next = max(1.0, zoomScale / 1.4)
        zoomScale = next <= 1.02 ? 1.0 : next
        panOffset = clampedPanOffset(panOffset, forScale: zoomScale)
    }

    func clampedPanOffset(_ proposed: CGSize, forScale scale: CGFloat) -> CGSize {
        guard scale > 1.001, viewportSize.width > 0, viewportSize.height > 0 else {
            return .zero
        }
        let scaledWidth = fitSize.width * scale
        let scaledHeight = fitSize.height * scale
        let maxX = max(0, (scaledWidth - viewportSize.width) / 2.0)
        let maxY = max(0, (scaledHeight - viewportSize.height) / 2.0)
        return CGSize(
            width: min(max(proposed.width, -maxX), maxX),
            height: min(max(proposed.height, -maxY), maxY)
        )
    }

    func handleKeyEvent(_ event: NSEvent) -> Bool {
        switch event.keyCode {
        case ViewerKeyCode.leftArrow:
            selectPrevious()
            return true
        case ViewerKeyCode.rightArrow:
            selectNext()
            return true
        case ViewerKeyCode.home:
            selectFirst()
            return true
        case ViewerKeyCode.end:
            selectLast()
            return true
        case ViewerKeyCode.tab:
            toggleCleanMode()
            return true
        case ViewerKeyCode.keyT:
            toggleFilmstrip()
            return true
        case ViewerKeyCode.keyI:
            toggleInspector()
            return true
        case ViewerKeyCode.keyJ:
            toggleZebraOverlay()
            return true
        case ViewerKeyCode.keyG:
            toggleGridOverlay()
            return true
        case ViewerKeyCode.keyZ:
            toggleFitAndActualSize()
            return true
        case ViewerKeyCode.key0:
            resetZoom()
            return true
        case ViewerKeyCode.key1:
            zoomToActualSize()
            return true
        case ViewerKeyCode.equalPlus:
            zoomIn()
            return true
        case ViewerKeyCode.minus:
            zoomOut()
            return true
        case ViewerKeyCode.escape:
            if isZoomed {
                resetZoom()
                return true
            }
            if let window = NSApp.keyWindow, window.styleMask.contains(.fullScreen) {
                window.toggleFullScreen(nil)
                return true
            }
            return false
        default:
            return false
        }
    }
}
