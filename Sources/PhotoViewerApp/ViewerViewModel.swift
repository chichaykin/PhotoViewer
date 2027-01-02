import AppKit
import CoreGraphics
import Foundation
import MediaEngine
import Observation
import PhotoCoachCore
import UniformTypeIdentifiers

struct ToastNotification: Equatable, Identifiable {
    let id = UUID()
    let icon: String
    let text: String
    let isWarning: Bool
    let revealURL: URL?
}

enum TrashConfirmationKind: String, Identifiable, Equatable, Sendable {
    case currentPhoto
    case rejectedPhotos

    var id: String { rawValue }
}

struct AICoachRequestProgress: Equatable, Sendable {
    let requestID: UUID
    var stage: AICoachProgressStage
    let startedAt: Date
    let providerLabel: String
}

@MainActor
@Observable
final class ViewerViewModel {
    var folderURL: URL?
    var assets: [PhotoAsset] = []
    var selectedIndex: Int = 0
    var currentDecoded: DecodedImageResult?
    var currentMetadata: PhotoMetadata?
    var currentHistogramResult: HistogramAnalysisResult?
    var currentVisionResult: VisionAnalysisResult?
    var currentCoachReport: PhotoCoachReport?
    var cameraProfile: CameraProfile
    var appLanguage: AppLanguage
    var coachSkillLevel: CoachSkillLevel
    var aiCoachSettings: AICoachSettings
    var aiCredentials: AICoachCredentials = AICoachCredentials()
    var aiCritiquesByAssetID: [String: AICoachCritique] = [:]
    var aiCoachProgressByAssetID: [String: AICoachRequestProgress] = [:]
    var aiCoachErrorsByAssetID: [String: String] = [:]
    var isPreviewingAICrop: Bool = false
    var isShowingAISettingsPopover: Bool = false
    var selectedGenre: SceneGenre = .auto
    var isLoadingImage: Bool = false
    var isScanningFolder: Bool = false
    var isLoadingHistogram: Bool = false
    var isLoadingVision: Bool = false
    var isFilmstripVisible: Bool = true
    var workspaceLayout: WorkspaceLayoutConfig
    var isInspectorVisible: Bool {
        get { workspaceLayout.isRightSidebarVisible }
        set {
            workspaceLayout.setSidebarVisible(newValue, for: .right)
            persistWorkspaceLayout()
        }
    }
    var isEffectiveLeftSidebarVisible: Bool {
        workspaceLayout.isSidebarEffectivelyVisible(.left)
    }
    var isEffectiveRightSidebarVisible: Bool {
        workspaceLayout.isSidebarEffectivelyVisible(.right)
    }
    var isShowingLayoutPopover: Bool = false
    var isZebraOverlayVisible: Bool = false
    var isGridOverlayVisible: Bool = false
    var isVisionOverlayVisible: Bool = false
    var isEditing: Bool = false
    var isPeekingOriginal: Bool = false
    var isDraggingStraighten: Bool = false
    var isExportingEdit: Bool = false
    var isReplacingOriginal: Bool = false
    var isShiftKeyPressed: Bool = false
    var assetRevisions: [String: Int] = [:]
    var draftEdit: PhotoEditParams = .identity
    var savedEdits: [String: PhotoEditParams] = [:]
    var currentRenderedEditedImage: CGImage?
    var isSessionSummaryPresented: Bool = false
    var filmstripFilter: FilmstripFilter = .all
    var cullingFlags: [String: CullingFlag] = [:]
    var activeTrashConfirmation: TrashConfirmationKind?
    private var isTrashing: Bool = false
    var activeToast: ToastNotification?
    var isCleanMode: Bool = false
    var histogramChannel: HistogramChannel = .all
    var folderSeverities: [String: FindingSeverity] = [:]
    var sessionSummary: SessionSummary?
    var statusMessage: String?

    // Zoom & pan state (single source of truth for both gestures and keyboard commands)
    var zoomScale: CGFloat = 1.0
    var panOffset: CGSize = .zero
    var viewportSize: CGSize = .zero
    var backingScaleFactor: CGFloat = 2.0

    let cache = ImagePrefetchCache()
    let analysisCache = PhotoAnalysisCache()
    let cullingStore = CullingStore()
    let editStore = EditStore()
    let aiCoachStore = AICoachStore()
    let aiCredentialsStore = AICoachCredentialsStore()
    let keyboardLayout = KeyboardLayoutResolver()
    private let coachEngine = ExposureCoachEngine()
    private static let cameraProfileDefaultsKey = "PhotoViewer.cameraProfile"
    private static let appLanguageDefaultsKey = "PhotoViewer.appLanguage"
    private static let coachSkillLevelDefaultsKey = "PhotoViewer.coachSkillLevel"
    private static let aiCoachSettingsDefaultsKey = "PhotoViewer.aiCoachSettings"
    private static let workspaceLayoutDefaultsKey = "PhotoViewer.workspaceLayout"
    private static let lastViewedLocationDefaultsKey = "PhotoViewer.lastViewedLocation"
    private var scannedRecursively: Bool = false
    private var hasAttemptedStartupRestore: Bool = false
    private var loadTask: Task<Void, Never>?
    private var openFolderTask: Task<Void, Never>?
    private var metadataTask: Task<Void, Never>?
    private var histogramTask: Task<Void, Never>?
    private var visionTask: Task<Void, Never>?
    private var folderScanTask: Task<Void, Never>?
    private var renderEditTask: Task<Void, Never>?
    private var aiCoachTasksByAssetID: [String: Task<Void, Never>] = [:]
    private var toastTask: Task<Void, Never>?
    private var folderMetadataByID: [String: PhotoMetadata] = [:]
    private var folderReportsByID: [String: PhotoCoachReport] = [:]

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.cameraProfileDefaultsKey),
           let decoded = try? JSONDecoder().decode(CameraProfile.self, from: data) {
            self.cameraProfile = decoded
        } else {
            self.cameraProfile = CameraProfile()
        }
        if let rawLang = UserDefaults.standard.string(forKey: Self.appLanguageDefaultsKey),
           let savedLang = AppLanguage(rawValue: rawLang) {
            self.appLanguage = savedLang
        } else {
            self.appLanguage = .system
        }
        if let rawSkill = UserDefaults.standard.string(forKey: Self.coachSkillLevelDefaultsKey),
           let savedSkill = CoachSkillLevel(rawValue: rawSkill) {
            self.coachSkillLevel = savedSkill
        } else {
            self.coachSkillLevel = .beginner
        }
        if let data = UserDefaults.standard.data(forKey: Self.aiCoachSettingsDefaultsKey),
           let decoded = try? JSONDecoder().decode(AICoachSettings.self, from: data) {
            self.aiCoachSettings = decoded
        } else {
            self.aiCoachSettings = AICoachSettings()
        }
        if let data = UserDefaults.standard.data(forKey: Self.workspaceLayoutDefaultsKey),
           let decoded = try? JSONDecoder().decode(WorkspaceLayoutConfig.self, from: data) {
            var normalized = decoded
            normalized.normalized()
            self.workspaceLayout = normalized
        } else {
            self.workspaceLayout = .defaultLayout
        }
        Task { [weak self] in
            guard let self else { return }
            let loaded = await self.aiCredentialsStore.loadCredentials()
            self.aiCredentials = loaded
        }
    }

    var resolvedLanguage: ResolvedLanguage {
        appLanguage.resolve()
    }

    var strings: AppStrings {
        AppStrings(language: resolvedLanguage, keys: keyboardLayout.labels)
    }

    func setAppLanguage(_ language: AppLanguage) {
        appLanguage = language
        UserDefaults.standard.set(language.rawValue, forKey: Self.appLanguageDefaultsKey)
        recomputeFolderReports()
        recomputeCoachReport()
    }

    func setCoachSkillLevel(_ level: CoachSkillLevel) {
        guard coachSkillLevel != level else { return }
        coachSkillLevel = level
        UserDefaults.standard.set(level.rawValue, forKey: Self.coachSkillLevelDefaultsKey)
        recomputeFolderReports()
        recomputeCoachReport()
    }

    func toggleCoachSkillLevel() {
        setCoachSkillLevel(coachSkillLevel == .beginner ? .pro : .beginner)
    }

    func updateCameraProfile(_ profile: CameraProfile) {
        cameraProfile = profile
        if let data = try? JSONEncoder().encode(profile) {
            UserDefaults.standard.set(data, forKey: Self.cameraProfileDefaultsKey)
        }
        recomputeFolderReports()
        recomputeCoachReport()
    }

    func setGenre(_ genre: SceneGenre) {
        guard selectedGenre != genre else { return }
        selectedGenre = genre
        recomputeFolderReports()
        recomputeCoachReport()
    }

    func recomputeCoachReport() {
        guard currentMetadata != nil || currentHistogramResult != nil || currentVisionResult != nil else {
            currentCoachReport = nil
            return
        }
        let report = coachEngine.analyze(
            metadata: currentMetadata ?? PhotoMetadata(),
            histogram: currentHistogramResult?.histogram,
            vision: currentVisionResult,
            profile: cameraProfile,
            genre: selectedGenre,
            skillLevel: coachSkillLevel,
            language: resolvedLanguage
        )
        currentCoachReport = report

        if let asset = currentAsset {
            folderReportsByID[asset.id] = report
            folderSeverities[asset.id] = report.overallSeverity
            if let metadata = currentMetadata {
                folderMetadataByID[asset.id] = metadata
            }
            refreshSessionSummary()
        }
    }

    private func recomputeFolderReports() {
        guard !folderMetadataByID.isEmpty else { return }
        var updatedReports: [String: PhotoCoachReport] = [:]
        var updatedSeverities: [String: FindingSeverity] = [:]
        for (id, metadata) in folderMetadataByID {
            let report = coachEngine.analyze(
                metadata: metadata,
                histogram: nil,
                vision: nil,
                profile: cameraProfile,
                genre: selectedGenre,
                skillLevel: coachSkillLevel,
                language: resolvedLanguage
            )
            updatedReports[id] = report
            updatedSeverities[id] = report.overallSeverity
        }
        folderReportsByID = updatedReports
        folderSeverities = updatedSeverities
        refreshSessionSummary()
    }

    private func refreshSessionSummary() {
        guard hasAssets else {
            sessionSummary = nil
            return
        }
        sessionSummary = SessionSummaryAggregator.aggregate(
            totalPhotos: assets.count,
            reportsByID: folderReportsByID,
            metadataByID: folderMetadataByID,
            profile: cameraProfile
        )
    }

    var currentFlag: CullingFlag {
        guard let asset = currentAsset else { return .unflagged }
        return cullingFlags[asset.id] ?? .unflagged
    }

    var picksCount: Int {
        assets.filter { cullingFlags[$0.id] == .pick }.count
    }

    var rejectsCount: Int {
        assets.filter { cullingFlags[$0.id] == .reject }.count
    }

    var pickedAssets: [PhotoAsset] {
        assets.filter { cullingFlags[$0.id] == .pick }
    }

    var rejectedAssets: [PhotoAsset] {
        assets.filter { cullingFlags[$0.id] == .reject }
    }

    var rejectedFilesTotalCount: Int {
        rejectedAssets.reduce(0) { $0 + $1.allFileURLs.count }
    }

    func flag(for asset: PhotoAsset) -> CullingFlag {
        cullingFlags[asset.id] ?? .unflagged
    }

    var filteredFilmstripItems: [(index: Int, asset: PhotoAsset)] {
        switch filmstripFilter {
        case .all:
            return assets.enumerated().map { (index: $0.offset, asset: $0.element) }
        case .picks:
            return assets.enumerated().compactMap { index, asset in
                cullingFlags[asset.id] == .pick ? (index: index, asset: asset) : nil
            }
        case .issues:
            return assets.enumerated().compactMap { index, asset in
                if let severity = folderSeverities[asset.id], severity >= .warning {
                    return (index: index, asset: asset)
                }
                return nil
            }
        case .rejects:
            return assets.enumerated().compactMap { index, asset in
                cullingFlags[asset.id] == .reject ? (index: index, asset: asset) : nil
            }
        }
    }

    var folderIssueCount: Int {
        folderSeverities.values.filter { $0 >= .warning }.count
    }

    var currentAsset: PhotoAsset? {
        guard assets.indices.contains(selectedIndex) else { return nil }
        return assets[selectedIndex]
    }

    var currentRelativeSubfolderPath: String? {
        guard let rootURL = folderURL?.standardizedFileURL,
              let assetDir = currentAsset?.displayURL.deletingLastPathComponent().standardizedFileURL else {
            return nil
        }
        let rootPath = rootURL.path
        let dirPath = assetDir.path
        guard dirPath != rootPath else { return nil }
        let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        guard dirPath.hasPrefix(prefix) else { return nil }
        let relative = String(dirPath.dropFirst(prefix.count))
        guard !relative.isEmpty else { return nil }
        return relative.split(separator: "/").joined(separator: " / ")
    }

    var hasAssets: Bool {
        !assets.isEmpty
    }

    var currentSavedEdit: PhotoEditParams? {
        guard let asset = currentAsset,
              let edit = savedEdits[asset.id],
              !edit.isIdentity else {
            return nil
        }
        return edit
    }

    var currentHasEdits: Bool {
        currentSavedEdit != nil
    }

    func hasEdits(for asset: PhotoAsset) -> Bool {
        guard let edit = savedEdits[asset.id] else { return false }
        return !edit.isIdentity
    }

    var displayedImage: CGImage? {
        if isPeekingOriginal {
            return currentDecoded?.image
        }
        return currentRenderedEditedImage ?? currentDecoded?.image
    }

    var autoVisionStraightenDegrees: Double? {
        guard let vision = currentVisionResult,
              let angle = vision.horizonAngleDegrees,
              vision.horizonConfidence >= 0.35,
              abs(angle) >= 0.2 else {
            return nil
        }
        return angle
    }

    var draftOrientedPixelSize: CGSize? {
        guard let decoded = currentDecoded else { return nil }
        let oriented = EditGeometryMath.orientedDimensions(
            width: Double(decoded.image.width),
            height: Double(decoded.image.height),
            quarterTurnsClockwise: draftEdit.quarterTurnsClockwise
        )
        return CGSize(width: oriented.width, height: oriented.height)
    }

    var draftOutputDimensionsText: String? {
        guard let base = currentDecoded?.pixelSize else { return nil }
        let oriented = EditGeometryMath.orientedDimensions(
            width: Double(base.width),
            height: Double(base.height),
            quarterTurnsClockwise: draftEdit.quarterTurnsClockwise
        )
        let w = max(1, Int((oriented.width * draftEdit.cropRect.width).rounded()))
        let h = max(1, Int((oriented.height * draftEdit.cropRect.height).rounded()))
        return "\(w) × \(h)"
    }

    var isZoomed: Bool {
        zoomScale > 1.01
    }

    var counterText: String {
        guard hasAssets else { return "0 / 0" }
        return "\(selectedIndex + 1) / \(assets.count)"
    }

    var dimensionsText: String? {
        if !isEditing, !isPeekingOriginal, currentHasEdits, let rendered = currentRenderedEditedImage {
            return "\(rendered.width) × \(rendered.height)"
        }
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

    private var activeCanvasImageSize: CGSize? {
        if isEditing, let oriented = draftOrientedPixelSize, oriented.width > 0, oriented.height > 0 {
            return oriented
        }
        if let img = displayedImage, img.width > 0, img.height > 0 {
            return CGSize(width: img.width, height: img.height)
        }
        return nil
    }

    var fitSize: CGSize {
        guard let imageSize = activeCanvasImageSize,
              viewportSize.width > 0,
              viewportSize.height > 0,
              imageSize.width > 0,
              imageSize.height > 0 else {
            return viewportSize
        }
        let stageInset: CGFloat = (isCleanMode || isEditing) ? 0 : 12
        let availWidth = max(1, viewportSize.width - stageInset)
        let availHeight = max(1, viewportSize.height - stageInset)
        let widthRatio = availWidth / imageSize.width
        let heightRatio = availHeight / imageSize.height
        let scale = min(widthRatio, heightRatio)
        return CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
    }

    /// Scale multiplier relative to aspect-fit size where 1 image pixel equals 1 physical screen pixel.
    var actualSizeScale: CGFloat {
        guard let imageSize = activeCanvasImageSize, fitSize.width > 0 else { return 1.0 }
        let scaleFactor = max(1.0, backingScaleFactor)
        let oneToOneWidthInPoints = imageSize.width / scaleFactor
        return max(1.0, oneToOneWidthInPoints / fitSize.width)
    }

    var maxZoomScale: CGFloat {
        max(actualSizeScale * 2.0, 4.0)
    }

    var zoomDisplayText: String {
        guard zoomScale > 1.01 else { return strings.fitZoomLabel }
        if abs(zoomScale - actualSizeScale) <= 0.05 {
            return "100%"
        }
        let percent = (zoomScale / actualSizeScale) * 100.0
        return "\(Int(percent.rounded()))%"
    }

    func restoreLastViewedLocationIfNeeded() {
        guard !hasAttemptedStartupRestore else { return }
        hasAttemptedStartupRestore = true
        guard !hasAssets, !isScanningFolder else { return }
        guard let saved = loadLastViewedLocation() else { return }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: saved.folderPath, isDirectory: &isDir),
              isDir.boolValue else {
            return
        }
        openLocation(
            url: saved.folderURL,
            includeSubfolders: saved.scannedRecursively,
            restoringLocation: saved
        )
    }

    private func persistLastViewedLocation() {
        guard let folderURL else { return }
        let location = LastViewedLocation(
            folderURL: folderURL,
            scannedRecursively: scannedRecursively,
            selectedAsset: currentAsset
        )
        if let data = try? JSONEncoder().encode(location) {
            UserDefaults.standard.set(data, forKey: Self.lastViewedLocationDefaultsKey)
        }
    }

    private func loadLastViewedLocation() -> LastViewedLocation? {
        guard let data = UserDefaults.standard.data(forKey: Self.lastViewedLocationDefaultsKey) else {
            return nil
        }
        return try? JSONDecoder().decode(LastViewedLocation.self, from: data)
    }

    func open(url: URL) {
        hasAttemptedStartupRestore = true
        openLocation(url: url, includeSubfolders: nil, restoringLocation: nil)
    }

    private func openLocation(
        url: URL,
        includeSubfolders: Bool?,
        restoringLocation: LastViewedLocation?
    ) {
        openFolderTask?.cancel()
        loadTask?.cancel()
        loadTask = nil
        metadataTask?.cancel()
        metadataTask = nil
        histogramTask?.cancel()
        histogramTask = nil
        visionTask?.cancel()
        visionTask = nil
        folderScanTask?.cancel()
        folderScanTask = nil
        renderEditTask?.cancel()
        renderEditTask = nil
        cancelAllAICoachTasks()

        isScanningFolder = true
        statusMessage = nil

        openFolderTask = Task { [weak self] in
            guard let self else { return }

            let scanOutcome: Result<FolderScanResult, Error> = await Task.detached(priority: .userInitiated) {
                let accessed = url.startAccessingSecurityScopedResource()
                defer {
                    if accessed {
                        url.stopAccessingSecurityScopedResource()
                    }
                }
                return Result { try FolderScanner.scan(opening: url, includeSubfolders: includeSubfolders) }
            }.value

            guard !Task.isCancelled else { return }
            self.isScanningFolder = false

            switch scanOutcome {
            case .failure(let error):
                if restoringLocation == nil {
                    self.statusMessage = error.localizedDescription
                }
            case .success(let result):
                if result.assets.isEmpty && restoringLocation != nil {
                    self.statusMessage = nil
                    return
                }

                self.folderURL = result.folderURL
                self.scannedRecursively = result.scannedRecursively
                self.assets = result.assets
                self.currentDecoded = nil
                self.currentMetadata = nil
                self.currentHistogramResult = nil
                self.currentVisionResult = nil
                self.currentCoachReport = nil
                self.isLoadingHistogram = false
                self.isLoadingVision = false
                self.folderMetadataByID.removeAll()
                self.folderReportsByID.removeAll()
                self.folderSeverities.removeAll()
                self.cullingFlags.removeAll()
                self.savedEdits.removeAll()
                self.assetRevisions.removeAll()
                self.aiCritiquesByAssetID.removeAll()
                self.cancelAllAICoachTasks()
                self.isPreviewingAICrop = false
                self.currentRenderedEditedImage = nil
                self.isEditing = false
                self.isPeekingOriginal = false
                self.isDraggingStraighten = false
                self.draftEdit = .identity
                self.activeTrashConfirmation = nil
                self.sessionSummary = nil
                self.filmstripFilter = .all
                self.resetZoom(animated: false)

                await self.cache.clear()
                await self.analysisCache.clear()
                let savedState = await self.cullingStore.loadState(for: result.folderURL)
                let savedEditState = await self.editStore.loadState(for: result.folderURL)
                let savedCritiques = await self.aiCoachStore.loadCritiques(
                    for: result.assets,
                    pruningOrphansIn: result.folderURL,
                    recursive: result.scannedRecursively
                )
                guard !Task.isCancelled else { return }

                let validIDs = Set(result.assets.map(\.id))
                self.cullingFlags = savedState.flagsByAssetID.filter { validIDs.contains($0.key) && $0.value != .unflagged }
                self.savedEdits = savedEditState.editsByAssetID.filter { validIDs.contains($0.key) && !$0.value.isIdentity }
                self.aiCritiquesByAssetID = savedCritiques

                guard !result.assets.isEmpty else {
                    self.statusMessage = "В папке «\(result.folderURL.lastPathComponent)» и её подпапках нет поддерживаемых фотографий."
                    self.persistLastViewedLocation()
                    return
                }
                self.statusMessage = nil

                let initialIndex: Int
                if let restoringLocation {
                    initialIndex = restoringLocation.resolveInitialIndex(
                        in: result.assets,
                        fallbackSelectionID: result.initialSelectionID
                    ) ?? 0
                } else {
                    initialIndex = result.initialSelectionID.flatMap { id in
                        result.assets.firstIndex(where: { $0.id == id })
                    } ?? 0
                }
                self.select(index: initialIndex, forceReload: true)
                self.startBackgroundFolderScan(for: result.assets)
            }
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

        if isEditing {
            commitCurrentDraftWithoutRendering()
        }

        selectedIndex = clamped
        persistLastViewedLocation()
        resetZoom(animated: false)
        loadTask?.cancel()
        metadataTask?.cancel()
        histogramTask?.cancel()
        visionTask?.cancel()
        renderEditTask?.cancel()
        currentMetadata = nil
        currentHistogramResult = nil
        currentVisionResult = nil
        currentCoachReport = nil
        currentRenderedEditedImage = nil
        isPeekingOriginal = false
        isDraggingStraighten = false
        isLoadingHistogram = false
        isLoadingVision = false
        isPreviewingAICrop = false

        let asset = assets[clamped]
        let expectedID = asset.id

        metadataTask = Task { [weak self] in
            guard let self else { return }
            let metadata = await self.analysisCache.metadata(for: asset)
            guard !Task.isCancelled, self.currentAsset?.id == expectedID else { return }
            self.currentMetadata = metadata
            self.recomputeCoachReport()
        }

        isLoadingImage = true
        loadTask = Task { [weak self] in
            guard let self else { return }

            if let cached = await self.cache.cachedFullImage(for: expectedID) {
                guard !Task.isCancelled, self.currentAsset?.id == expectedID else { return }
                self.currentDecoded = cached
                self.isLoadingImage = false
                if let edit = self.savedEdits[expectedID], !edit.isIdentity {
                    self.renderSavedEditIfNeeded(for: expectedID, decoded: cached.image, edit: edit)
                } else {
                    self.startHistogramAnalysis(assetID: expectedID, image: cached.image)
                }
                self.startVisionAnalysis(assetID: expectedID, image: cached.image)
                await self.cache.prefetch(around: self.selectedIndex, in: self.assets, radius: 2)
                return
            }

            let decoded = await self.cache.fullImage(for: asset)
            guard !Task.isCancelled, self.currentAsset?.id == expectedID else { return }
            self.currentDecoded = decoded
            self.isLoadingImage = false
            if let decoded {
                self.statusMessage = nil
                if let edit = self.savedEdits[expectedID], !edit.isIdentity {
                    self.renderSavedEditIfNeeded(for: expectedID, decoded: decoded.image, edit: edit)
                } else {
                    self.startHistogramAnalysis(assetID: expectedID, image: decoded.image)
                }
                self.startVisionAnalysis(assetID: expectedID, image: decoded.image)
            } else {
                self.statusMessage = "Не удалось декодировать «\(asset.displayName)»."
            }
            await self.cache.prefetch(around: self.selectedIndex, in: self.assets, radius: 2)
        }
    }

    private func startVisionAnalysis(assetID: String, image: CGImage) {
        visionTask?.cancel()
        isLoadingVision = true
        visionTask = Task { [weak self] in
            guard let self else { return }
            if let cached = await self.analysisCache.cachedVision(for: assetID) {
                guard !Task.isCancelled, self.currentAsset?.id == assetID else { return }
                self.currentVisionResult = cached
                self.isLoadingVision = false
                self.recomputeCoachReport()
                return
            }
            let result = await self.analysisCache.vision(for: assetID, image: image)
            guard !Task.isCancelled, self.currentAsset?.id == assetID else { return }
            self.currentVisionResult = result
            self.isLoadingVision = false
            self.recomputeCoachReport()
        }
    }

    private func startBackgroundFolderScan(for snapshotAssets: [PhotoAsset]) {
        folderScanTask?.cancel()
        refreshSessionSummary()
        let profileSnapshot = cameraProfile
        let genreSnapshot = selectedGenre
        let skillSnapshot = coachSkillLevel
        let langSnapshot = resolvedLanguage
        let engine = coachEngine

        folderScanTask = Task(priority: .utility) { [weak self] in
            guard let self else { return }
            var batchMetadata: [String: PhotoMetadata] = [:]
            var batchReports: [String: PhotoCoachReport] = [:]
            var processed = 0

            for asset in snapshotAssets {
                if Task.isCancelled { return }
                let metadata = await self.analysisCache.metadata(for: asset)
                if Task.isCancelled { return }
                let report = engine.analyze(
                    metadata: metadata,
                    histogram: nil,
                    vision: nil,
                    profile: profileSnapshot,
                    genre: genreSnapshot,
                    skillLevel: skillSnapshot,
                    language: langSnapshot
                )
                batchMetadata[asset.id] = metadata
                batchReports[asset.id] = report
                processed += 1

                if processed % 20 == 0 {
                    self.mergeFolderScanBatch(metadata: batchMetadata, reports: batchReports)
                    batchMetadata.removeAll(keepingCapacity: true)
                    batchReports.removeAll(keepingCapacity: true)
                }
            }

            if !batchMetadata.isEmpty {
                self.mergeFolderScanBatch(metadata: batchMetadata, reports: batchReports)
            }
            self.refreshSessionSummary()
        }
    }

    private func mergeFolderScanBatch(
        metadata: [String: PhotoMetadata],
        reports: [String: PhotoCoachReport]
    ) {
        for (id, meta) in metadata {
            folderMetadataByID[id] = meta
        }
        for (id, report) in reports {
            // Preserve deeper report (with histogram/vision) for the currently selected photo.
            if id == currentAsset?.id, currentCoachReport != nil {
                continue
            }
            folderReportsByID[id] = report
            folderSeverities[id] = report.overallSeverity
        }
        refreshSessionSummary()
    }

    func selectFirstAsset(withCategory category: FindingCategory) {
        guard let targetIndex = assets.firstIndex(where: { asset in
            folderReportsByID[asset.id]?.findings.contains(where: { $0.category == category && $0.severity >= .warning }) == true
        }) else {
            return
        }
        isSessionSummaryPresented = false
        select(index: targetIndex)
    }

    private func startHistogramAnalysis(assetID: String, image: CGImage) {
        histogramTask?.cancel()
        isLoadingHistogram = true
        histogramTask = Task { [weak self] in
            guard let self else { return }
            if let cached = await self.analysisCache.cachedHistogram(for: assetID) {
                guard !Task.isCancelled, self.currentAsset?.id == assetID else { return }
                self.currentHistogramResult = cached
                self.isLoadingHistogram = false
                self.recomputeCoachReport()
                return
            }
            let result = await self.analysisCache.histogram(for: assetID, image: image)
            guard !Task.isCancelled, self.currentAsset?.id == assetID else { return }
            self.currentHistogramResult = result
            self.isLoadingHistogram = false
            self.recomputeCoachReport()
        }
    }

    func selectNext() {
        guard hasAssets else { return }
        if filmstripFilter == .all {
            if selectedIndex + 1 < assets.count {
                select(index: selectedIndex + 1)
            }
            return
        }
        let items = filteredFilmstripItems
        guard !items.isEmpty else { return }
        if let currentPos = items.firstIndex(where: { $0.index == selectedIndex }) {
            let nextPos = min(currentPos + 1, items.count - 1)
            select(index: items[nextPos].index)
        } else {
            let target = items.first(where: { $0.index > selectedIndex }) ?? items.first!
            select(index: target.index)
        }
    }

    func selectPrevious() {
        guard hasAssets else { return }
        if filmstripFilter == .all {
            if selectedIndex > 0 {
                select(index: selectedIndex - 1)
            }
            return
        }
        let items = filteredFilmstripItems
        guard !items.isEmpty else { return }
        if let currentPos = items.firstIndex(where: { $0.index == selectedIndex }) {
            let prevPos = max(currentPos - 1, 0)
            select(index: items[prevPos].index)
        } else {
            let target = items.last(where: { $0.index < selectedIndex }) ?? items.last!
            select(index: target.index)
        }
    }

    // MARK: - Culling & File Actions

    func togglePickCurrent() {
        guard let asset = currentAsset else { return }
        let next: CullingFlag = currentFlag == .pick ? .unflagged : .pick
        setFlag(next, for: asset)
    }

    func toggleRejectCurrent() {
        guard let asset = currentAsset else { return }
        let next: CullingFlag = currentFlag == .reject ? .unflagged : .reject
        setFlag(next, for: asset)
    }

    func clearFlagCurrent() {
        guard let asset = currentAsset, currentFlag != .unflagged else { return }
        setFlag(.unflagged, for: asset)
    }

    func setFlag(_ flag: CullingFlag, for asset: PhotoAsset) {
        if flag == .unflagged {
            cullingFlags.removeValue(forKey: asset.id)
            showToast(icon: "tag.slash", text: strings.toastFlagCleared)
        } else if flag == .pick {
            cullingFlags[asset.id] = .pick
            showToast(icon: "star.fill", text: strings.toastPicked)
        } else {
            cullingFlags[asset.id] = .reject
            showToast(icon: "xmark.circle.fill", text: strings.toastRejected, isWarning: true)
        }

        if let folderURL {
            let assetID = asset.id
            Task {
                _ = try? await cullingStore.setFlag(flag, for: assetID, in: folderURL)
            }
        }
    }

    func requestTrashRejected() {
        guard rejectsCount > 0,
              activeTrashConfirmation == nil,
              !isSessionSummaryPresented,
              !isTrashing else {
            return
        }
        activeTrashConfirmation = .rejectedPhotos
    }

    func confirmTrashRejected() {
        let targets = rejectedAssets
        guard !targets.isEmpty else { return }
        Task {
            await performTrash(targets: targets)
        }
    }

    func requestTrashCurrent() {
        guard currentAsset != nil,
              activeTrashConfirmation == nil,
              !isSessionSummaryPresented,
              !isTrashing else {
            return
        }
        activeTrashConfirmation = .currentPhoto
    }

    func confirmTrashCurrent() {
        guard let asset = currentAsset else { return }
        Task {
            await performTrash(targets: [asset])
        }
    }

    func dismissTrashDialog() {
        activeTrashConfirmation = nil
    }

    func confirmTrashDialog(_ kind: TrashConfirmationKind) {
        guard activeTrashConfirmation == kind else { return }
        activeTrashConfirmation = nil
        switch kind {
        case .currentPhoto:
            confirmTrashCurrent()
        case .rejectedPhotos:
            confirmTrashRejected()
        }
    }

    private func performTrash(targets: [PhotoAsset]) async {
        guard !isTrashing else { return }
        isTrashing = true
        defer { isTrashing = false }

        let trashFolderURL = folderURL?.standardizedFileURL
        let result = await Task.detached(priority: .userInitiated) {
            FileActionsService.moveToTrash(assets: targets)
        }.value

        let trashedSet = Set(result.trashedAssetIDs)
        if !trashedSet.isEmpty {
            let trashedAssets = targets.filter { trashedSet.contains($0.id) }
            let idsToRemove = Array(trashedSet)

            for id in trashedSet {
                aiCoachTasksByAssetID.removeValue(forKey: id)?.cancel()
                aiCoachProgressByAssetID.removeValue(forKey: id)
                aiCoachErrorsByAssetID.removeValue(forKey: id)
            }

            await aiCoachStore.removeCritiques(for: trashedAssets)

            var storeFolderURLs: [URL] = []
            var seenFolderPaths = Set<String>()
            if let trashFolderURL,
               seenFolderPaths.insert(trashFolderURL.path).inserted {
                storeFolderURLs.append(trashFolderURL)
            }
            for asset in trashedAssets {
                let dirURL = asset.displayURL.deletingLastPathComponent().standardizedFileURL
                if seenFolderPaths.insert(dirURL.path).inserted {
                    storeFolderURLs.append(dirURL)
                }
            }
            for dirURL in storeFolderURLs {
                _ = try? await cullingStore.removeAssets(idsToRemove, in: dirURL)
                _ = try? await editStore.removeAssets(idsToRemove, in: dirURL)
            }
            for id in idsToRemove {
                await cache.invalidate(assetID: id)
                await analysisCache.invalidate(assetID: id)
            }

            if folderURL?.standardizedFileURL == trashFolderURL {
                let previousIndex = selectedIndex
                let previousCurrentID = currentAsset?.id

                assets.removeAll { trashedSet.contains($0.id) }
                for id in trashedSet {
                    cullingFlags.removeValue(forKey: id)
                    savedEdits.removeValue(forKey: id)
                    aiCritiquesByAssetID.removeValue(forKey: id)
                    folderMetadataByID.removeValue(forKey: id)
                    folderReportsByID.removeValue(forKey: id)
                    folderSeverities.removeValue(forKey: id)
                }

                if let previousCurrentID, trashedSet.contains(previousCurrentID) {
                    isPreviewingAICrop = false

                    if isEditing {
                        isEditing = false
                        isPeekingOriginal = false
                        isDraggingStraighten = false
                        draftEdit = .identity
                    }
                }

                refreshSessionSummary()

                if assets.isEmpty {
                    loadTask?.cancel()
                    loadTask = nil
                    metadataTask?.cancel()
                    metadataTask = nil
                    histogramTask?.cancel()
                    histogramTask = nil
                    visionTask?.cancel()
                    visionTask = nil
                    folderScanTask?.cancel()
                    folderScanTask = nil
                    renderEditTask?.cancel()
                    renderEditTask = nil
                    cancelAllAICoachTasks()
                    currentDecoded = nil
                    currentRenderedEditedImage = nil
                    currentMetadata = nil
                    currentHistogramResult = nil
                    currentVisionResult = nil
                    currentCoachReport = nil
                    isLoadingImage = false
                    isLoadingHistogram = false
                    isLoadingVision = false
                    isDraggingStraighten = false
                    isPreviewingAICrop = false
                    draftEdit = .identity
                    isEditing = false
                    isPeekingOriginal = false
                    selectedIndex = 0
                    persistLastViewedLocation()
                    statusMessage = "Все фотографии из папки перемещены в Корзину."
                } else if let previousCurrentID,
                          let keptIndex = assets.firstIndex(where: { $0.id == previousCurrentID }) {
                    selectedIndex = keptIndex
                } else {
                    let nextIndex = min(previousIndex, assets.count - 1)
                    select(index: nextIndex, forceReload: true)
                }
            }
        }

        if result.failures.isEmpty {
            showToast(
                icon: "trash.fill",
                text: "В Корзину: \(result.trashedAssetIDs.count) кадров (\(result.trashedFileCount) ф.)"
            )
        } else {
            showToast(
                icon: "exclamationmark.triangle.fill",
                text: "Ошибок при удалении: \(result.failures.count)",
                isWarning: true,
                durationSeconds: 4.5
            )
        }
    }

    func exportPickedAssetsToSelected() {
        guard let folderURL, !pickedAssets.isEmpty else { return }
        let targets = pickedAssets

        Task {
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    try FileActionsService.copyToSelectedSubfolder(assets: targets, in: folderURL)
                }.value

                if result.failures.isEmpty {
                    let message: String
                    if result.skippedExistingCount > 0 {
                        message = "В Selected/: +\(result.copiedFileCount) ф. (пропущено \(result.skippedExistingCount))"
                    } else {
                        message = "Скопировано в Selected/: \(result.copiedFileCount) ф."
                    }
                    showToast(
                        icon: "folder.badge.checkmark",
                        text: message,
                        revealURL: result.destinationFolderURL,
                        durationSeconds: 5.0
                    )
                } else {
                    showToast(
                        icon: "exclamationmark.triangle.fill",
                        text: "Скопировано \(result.copiedFileCount), ошибок: \(result.failures.count)",
                        isWarning: true,
                        revealURL: result.destinationFolderURL,
                        durationSeconds: 5.0
                    )
                }
            } catch {
                showToast(
                    icon: "exclamationmark.triangle.fill",
                    text: "Ошибка экспорта: \(error.localizedDescription)",
                    isWarning: true,
                    durationSeconds: 4.5
                )
            }
        }
    }

    func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func dismissToast() {
        toastTask?.cancel()
        activeToast = nil
    }

    func showToast(
        icon: String,
        text: String,
        isWarning: Bool = false,
        revealURL: URL? = nil,
        durationSeconds: Double = 2.2
    ) {
        toastTask?.cancel()
        let toast = ToastNotification(icon: icon, text: text, isWarning: isWarning, revealURL: revealURL)
        activeToast = toast
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(durationSeconds))
            guard !Task.isCancelled, let self, self.activeToast?.id == toast.id else { return }
            self.activeToast = nil
        }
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
        if isCleanMode {
            isCleanMode = false
            isFilmstripVisible = true
            return
        }
        isFilmstripVisible.toggle()
    }

    func openLayoutCustomization() {
        guard hasAssets else { return }
        if isCleanMode {
            isCleanMode = false
        }
        isShowingLayoutPopover = true
    }

    func toggleLeftSidebar() {
        if isCleanMode {
            isCleanMode = false
            if !workspaceLayout.isSidebarEffectivelyVisible(.left) {
                if !workspaceLayout.toggleSidebar(.left) {
                    openLayoutCustomization()
                    showToast(icon: "sidebar.left", text: strings.layoutEmptySideToast(.left))
                    return
                }
                persistWorkspaceLayout()
            }
            return
        }
        if !workspaceLayout.toggleSidebar(.left) {
            openLayoutCustomization()
            showToast(icon: "sidebar.left", text: strings.layoutEmptySideToast(.left))
            return
        }
        persistWorkspaceLayout()
    }

    func toggleRightSidebar() {
        if isCleanMode {
            isCleanMode = false
            if !workspaceLayout.isSidebarEffectivelyVisible(.right) {
                if !workspaceLayout.toggleSidebar(.right) {
                    openLayoutCustomization()
                    showToast(icon: "sidebar.right", text: strings.layoutEmptySideToast(.right))
                    return
                }
                persistWorkspaceLayout()
            }
            return
        }
        if isEditing {
            exitEditMode(commit: true)
            workspaceLayout.setSidebarVisible(true, for: .right)
            persistWorkspaceLayout()
            return
        }
        if !workspaceLayout.toggleSidebar(.right) {
            openLayoutCustomization()
            showToast(icon: "sidebar.right", text: strings.layoutEmptySideToast(.right))
            return
        }
        persistWorkspaceLayout()
    }

    func toggleInspector() {
        toggleRightSidebar()
    }

    func revealWidget(_ id: InspectorWidgetID) {
        if isCleanMode {
            isCleanMode = false
        }
        let targetSide = workspaceLayout.placement(for: id).side
        if isEditing && targetSide == .right {
            exitEditMode(commit: true)
        }
        workspaceLayout.revealWidget(id)
        persistWorkspaceLayout()
    }

    func toggleWidgetVisibility(_ id: InspectorWidgetID) {
        workspaceLayout.toggleVisibility(of: id)
        persistWorkspaceLayout()
    }

    func setWidgetVisibility(_ visible: Bool, for id: InspectorWidgetID) {
        workspaceLayout.setVisibility(visible, for: id)
        persistWorkspaceLayout()
    }

    func toggleWidgetCollapsed(_ id: InspectorWidgetID) {
        workspaceLayout.toggleCollapsed(of: id)
        persistWorkspaceLayout()
    }

    func flipWidgetSide(_ id: InspectorWidgetID) {
        let targetSide = workspaceLayout.placement(for: id).side.opposite
        if isEditing && targetSide == .right {
            exitEditMode(commit: true)
        }
        workspaceLayout.flipSide(of: id)
        persistWorkspaceLayout()
    }

    func moveWidgetUp(_ id: InspectorWidgetID, visibleOnly: Bool = false) {
        workspaceLayout.moveUp(id, visibleOnly: visibleOnly)
        persistWorkspaceLayout()
    }

    func moveWidgetDown(_ id: InspectorWidgetID, visibleOnly: Bool = false) {
        workspaceLayout.moveDown(id, visibleOnly: visibleOnly)
        persistWorkspaceLayout()
    }

    func moveWidget(_ id: InspectorWidgetID, toSide targetSide: PanelSide, before targetID: InspectorWidgetID?) {
        if isCleanMode {
            isCleanMode = false
        }
        if isEditing && targetSide == .right {
            exitEditMode(commit: true)
        }
        workspaceLayout.moveWidget(id, toSide: targetSide, before: targetID)
        persistWorkspaceLayout()
    }

    func dropWidgetOnto(_ draggedID: InspectorWidgetID, targetID: InspectorWidgetID, side targetSide: PanelSide) {
        if isCleanMode {
            isCleanMode = false
        }
        if isEditing && targetSide == .right {
            exitEditMode(commit: true)
        }
        workspaceLayout.dropWidget(draggedID, onto: targetID, on: targetSide)
        persistWorkspaceLayout()
    }

    func applyLayoutPreset(_ preset: WorkspaceLayoutPreset) {
        if isEditing {
            exitEditMode(commit: true)
        }
        workspaceLayout.applyPreset(preset)
        persistWorkspaceLayout()
    }

    func resetWorkspaceLayout() {
        if isEditing {
            exitEditMode(commit: true)
        }
        workspaceLayout = .defaultLayout
        persistWorkspaceLayout()
    }

    private func persistWorkspaceLayout() {
        if let data = try? JSONEncoder().encode(workspaceLayout) {
            UserDefaults.standard.set(data, forKey: Self.workspaceLayoutDefaultsKey)
        }
    }

    func toggleZebraOverlay() {
        isZebraOverlayVisible.toggle()
    }

    func toggleGridOverlay() {
        isGridOverlayVisible.toggle()
    }

    func toggleVisionOverlay() {
        isVisionOverlayVisible.toggle()
    }

    func toggleSessionSummary() {
        isSessionSummaryPresented.toggle()
    }

    func zoomToPrimarySubject() {
        if isZoomed {
            resetZoom(animated: true)
            return
        }
        guard let focus = currentVisionResult?.primaryFocusPoint else {
            zoomToActualSize()
            return
        }
        zoomToNormalizedPoint(CGPoint(x: focus.x, y: focus.y))
    }

    func zoomToNormalizedPoint(_ point: CGPoint) {
        let targetScale = actualSizeScale
        guard targetScale > 1.01, fitSize.width > 0, fitSize.height > 0 else {
            zoomScale = 1.0
            panOffset = .zero
            return
        }
        let dxFromCenter = (point.x - 0.5) * fitSize.width
        let dyFromCenter = (point.y - 0.5) * fitSize.height
        let desiredOffset = CGSize(
            width: -dxFromCenter * targetScale,
            height: -dyFromCenter * targetScale
        )
        zoomScale = targetScale
        panOffset = clampedPanOffset(desiredOffset, forScale: targetScale)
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

    // MARK: - Non-Destructive Geometry Editing

    func enterEditMode() {
        guard currentAsset != nil, currentDecoded != nil else { return }
        if isEditing { return }
        resetZoom(animated: false)
        draftEdit = currentSavedEdit ?? .identity
        isPeekingOriginal = false
        isDraggingStraighten = false
        isEditing = true
        if isCleanMode {
            isCleanMode = false
        }
    }

    func toggleEditMode() {
        if isEditing {
            exitEditMode(commit: true)
        } else {
            enterEditMode()
        }
    }

    func exitEditMode(commit: Bool) {
        guard isEditing else { return }
        isDraggingStraighten = false
        isPeekingOriginal = false

        if !commit {
            draftEdit = currentSavedEdit ?? .identity
            isEditing = false
            resetZoom(animated: false)
            return
        }

        let committed = draftEdit
        let previous = currentSavedEdit ?? .identity
        isEditing = false
        resetZoom(animated: false)

        guard let asset = currentAsset, let decoded = currentDecoded else { return }

        if committed == previous {
            if !committed.isIdentity && currentRenderedEditedImage == nil {
                renderSavedEditIfNeeded(for: asset.id, decoded: decoded.image, edit: committed)
            }
            return
        }

        if committed.isIdentity {
            savedEdits.removeValue(forKey: asset.id)
            currentRenderedEditedImage = nil
            startHistogramAnalysis(assetID: asset.id, image: decoded.image)
            persistEdit(nil, for: asset.id)
            showToast(icon: "arrow.uturn.backward", text: strings.editToastReset)
        } else {
            savedEdits[asset.id] = committed
            persistEdit(committed, for: asset.id)
            renderSavedEditIfNeeded(for: asset.id, decoded: decoded.image, edit: committed)
            showToast(icon: "checkmark.circle.fill", text: strings.editToastSaved)
        }
    }

    private func commitCurrentDraftWithoutRendering() {
        guard let asset = currentAsset else {
            isEditing = false
            return
        }
        let committed = draftEdit
        let previous = currentSavedEdit ?? .identity
        isEditing = false
        isDraggingStraighten = false
        isPeekingOriginal = false
        if committed == previous { return }
        if committed.isIdentity {
            savedEdits.removeValue(forKey: asset.id)
            persistEdit(nil, for: asset.id)
        } else {
            savedEdits[asset.id] = committed
            persistEdit(committed, for: asset.id)
        }
    }

    private func persistEdit(_ params: PhotoEditParams?, for assetID: String) {
        guard let folderURL else { return }
        Task {
            _ = try? await editStore.setEdit(params, for: assetID, in: folderURL)
        }
    }

    private func renderSavedEditIfNeeded(
        for assetID: String,
        decoded: CGImage,
        edit: PhotoEditParams
    ) {
        renderEditTask?.cancel()
        renderEditTask = Task { [weak self] in
            let rendered = await Task.detached(priority: .userInitiated) {
                ImageEditRenderer.render(cgImage: decoded, params: edit)
            }.value
            guard !Task.isCancelled,
                  let self,
                  self.currentAsset?.id == assetID else {
                return
            }
            self.currentRenderedEditedImage = rendered
            if let rendered {
                self.recomputeHistogramForEditedImage(rendered, expectedAssetID: assetID)
            }
        }
    }

    private func recomputeHistogramForEditedImage(_ image: CGImage, expectedAssetID: String) {
        histogramTask?.cancel()
        isLoadingHistogram = true
        histogramTask = Task { [weak self] in
            let result = await Task.detached(priority: .utility) {
                HistogramCalculator.calculate(from: image)
            }.value
            guard !Task.isCancelled,
                  let self,
                  self.currentAsset?.id == expectedAssetID else {
                return
            }
            self.currentHistogramResult = result
            self.isLoadingHistogram = false
            self.recomputeCoachReport()
        }
    }

    func applyAutoHorizonFromVision() {
        guard let angle = autoVisionStraightenDegrees else { return }
        let flipSign: Double = (draftEdit.flipHorizontal != draftEdit.flipVertical) ? -1.0 : 1.0
        let correction = PhotoEditParams.clampAngle(-angle * flipSign)
        draftEdit.straightenDegrees = (correction * 10.0).rounded() / 10.0
        showToast(
            icon: "level",
            text: String(format: "%@ (%+.1f°)", strings.editToastAutoLeveled, draftEdit.straightenDegrees)
        )
    }

    func openEditModeAndAutoStraighten() {
        enterEditMode()
        applyAutoHorizonFromVision()
    }

    func rotateDraftLeft90() {
        draftEdit.rotateCounterClockwise()
        draftEdit.cropRect = PhotoEditParams.fullFrameCrop
        if draftEdit.aspectPreset != .free && draftEdit.aspectPreset != .original {
            reapplyDraftAspectPreset()
        }
    }

    func rotateDraftRight90() {
        draftEdit.rotateClockwise()
        draftEdit.cropRect = PhotoEditParams.fullFrameCrop
        if draftEdit.aspectPreset != .free && draftEdit.aspectPreset != .original {
            reapplyDraftAspectPreset()
        }
    }

    func flipDraftHorizontal() {
        draftEdit.flipHorizontal.toggle()
    }

    func flipDraftVertical() {
        draftEdit.flipVertical.toggle()
    }

    func selectDraftAspectPreset(_ preset: CropAspectPreset) {
        draftEdit.aspectPreset = preset
        reapplyDraftAspectPreset()
    }

    private func reapplyDraftAspectPreset() {
        guard let oriented = draftOrientedPixelSize else { return }
        guard let aspect = EditGeometryMath.targetPixelAspect(
            for: draftEdit.aspectPreset,
            orientedWidth: oriented.width,
            orientedHeight: oriented.height
        ) else {
            return
        }
        draftEdit.cropRect = EditGeometryMath.centeredCropRect(
            orientedWidth: oriented.width,
            orientedHeight: oriented.height,
            targetPixelAspect: aspect
        )
    }

    func swapDraftCropOrientation() {
        guard let oriented = draftOrientedPixelSize else { return }
        draftEdit.cropRect = EditGeometryMath.swapCropOrientation(
            cropRect: draftEdit.cropRect,
            orientedWidth: oriented.width,
            orientedHeight: oriented.height
        )
    }

    func draftLockedPixelAspect() -> Double? {
        guard let oriented = draftOrientedPixelSize else { return nil }
        guard draftEdit.aspectPreset != .free else { return nil }
        let pxW = draftEdit.cropRect.width * oriented.width
        let pxH = draftEdit.cropRect.height * oriented.height
        guard pxW > 0, pxH > 0 else { return nil }
        return pxW / pxH
    }

    func resetDraftEdit() {
        draftEdit = .identity
    }

    func resetCurrentSavedEdit() {
        guard let asset = currentAsset, let decoded = currentDecoded else { return }
        if isEditing {
            draftEdit = .identity
            return
        }
        guard currentHasEdits else { return }
        savedEdits.removeValue(forKey: asset.id)
        currentRenderedEditedImage = nil
        isPeekingOriginal = false
        persistEdit(nil, for: asset.id)
        startHistogramAnalysis(assetID: asset.id, image: decoded.image)
        showToast(icon: "arrow.uturn.backward", text: strings.editToastReset)
    }

    func updateModifierFlags(_ flags: NSEvent.ModifierFlags) {
        let relevant = flags.intersection([.shift, .command, .control, .option])
        isShiftKeyPressed = (relevant == .shift)
    }

    var canOverwriteCurrentOriginal: Bool {
        guard let asset = currentAsset else { return false }
        return ImageEditRenderer.canOverwriteOriginal(asset: asset)
    }

    func assetRevision(for assetID: String) -> Int {
        assetRevisions[assetID] ?? 0
    }

    func overwriteCurrentOriginal() {
        guard let asset = currentAsset, !isExportingEdit else { return }
        let paramsToExport = isEditing ? draftEdit : (currentSavedEdit ?? .identity)
        if paramsToExport.isIdentity {
            return
        }
        guard ImageEditRenderer.canOverwriteOriginal(asset: asset) else {
            showToast(
                icon: "exclamationmark.triangle.fill",
                text: strings.editToastReplaceUnsupported,
                isWarning: true,
                durationSeconds: 4.0
            )
            return
        }

        let exportFolderURL = folderURL
        isExportingEdit = true
        isReplacingOriginal = true
        Task { [weak self] in
            guard let self else { return }
            do {
                let (outputURL, updatedFileSize, updatedModDate) = try await Task.detached(priority: .userInitiated) {
                    let url = try ImageEditRenderer.overwriteOriginal(
                        asset: asset,
                        params: paramsToExport
                    )
                    let displayValues = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
                    var totalSize = Int64(displayValues?.fileSize ?? 0)
                    var latestDate = displayValues?.contentModificationDate
                    if let rawURL = asset.rawURL, rawURL.standardizedFileURL != url.standardizedFileURL {
                        let rawValues = try? rawURL.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
                        totalSize += Int64(rawValues?.fileSize ?? 0)
                        if let rawDate = rawValues?.contentModificationDate {
                            latestDate = max(latestDate ?? rawDate, rawDate)
                        }
                    }
                    return (url, totalSize, latestDate)
                }.value

                await self.cache.invalidate(assetID: asset.id)
                await self.analysisCache.invalidate(assetID: asset.id)

                self.savedEdits.removeValue(forKey: asset.id)
                self.persistEdit(nil, for: asset.id)

                if self.folderURL == exportFolderURL {
                    self.folderMetadataByID.removeValue(forKey: asset.id)
                    self.folderReportsByID.removeValue(forKey: asset.id)
                    self.folderSeverities.removeValue(forKey: asset.id)
                    self.assetRevisions[asset.id, default: 0] += 1

                    if let idx = self.assets.firstIndex(where: { $0.id == asset.id }) {
                        self.assets[idx] = PhotoAsset(
                            id: asset.id,
                            displayName: asset.displayName,
                            rawURL: asset.rawURL,
                            jpegURL: asset.jpegURL,
                            primaryKind: asset.primaryKind,
                            fileSizeBytes: updatedFileSize,
                            modificationDate: updatedModDate
                        )

                        if self.currentAsset?.id == asset.id {
                            self.isEditing = false
                            self.isPeekingOriginal = false
                            self.isDraggingStraighten = false
                            self.draftEdit = .identity
                            self.currentRenderedEditedImage = nil
                            self.select(index: idx, forceReload: true)
                        }
                    }

                    self.refreshSessionSummary()
                }

                self.isExportingEdit = false
                self.isReplacingOriginal = false
                self.showToast(
                    icon: "checkmark.circle.fill",
                    text: "\(self.strings.editToastReplaced) \(outputURL.lastPathComponent)",
                    revealURL: outputURL,
                    durationSeconds: 5.0
                )
            } catch {
                self.isExportingEdit = false
                self.isReplacingOriginal = false
                self.showToast(
                    icon: "exclamationmark.triangle.fill",
                    text: "\(self.strings.editToastReplaceFailed): \(error.localizedDescription)",
                    isWarning: true,
                    durationSeconds: 4.5
                )
            }
        }
    }

    func confirmEditModeAndExportCopy() {
        guard isEditing, !isExportingEdit else { return }
        if draftEdit.isIdentity {
            exitEditMode(commit: true)
            return
        }
        exportCurrentEditedCopy()
    }

    func exportCurrentEditedCopy() {
        guard let asset = currentAsset, let folderURL, !isExportingEdit else { return }
        let paramsToExport = isEditing ? draftEdit : (currentSavedEdit ?? .identity)
        if paramsToExport.isIdentity {
            return
        }

        let sourceAssetID = asset.id
        let exportFolderURL = folderURL
        isExportingEdit = true
        Task { [weak self] in
            guard let self else { return }
            do {
                let (outputURL, fileEntry) = try await Task.detached(priority: .userInitiated) {
                    let url = try ImageEditRenderer.exportEditedCopy(
                        asset: asset,
                        params: paramsToExport
                    )
                    let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
                    let entry = FileEntry(
                        url: url,
                        fileSizeBytes: Int64(values?.fileSize ?? 0),
                        modificationDate: values?.contentModificationDate
                    )
                    return (url, entry)
                }.value

                self.savedEdits.removeValue(forKey: sourceAssetID)
                self.persistEdit(nil, for: sourceAssetID)

                let stillViewingSource = (self.currentAsset?.id == sourceAssetID)
                if stillViewingSource {
                    // Clear edit state before select(index:) so it does not re-persist draftEdit onto the original.
                    self.isEditing = false
                    self.isPeekingOriginal = false
                    self.isDraggingStraighten = false
                    self.draftEdit = .identity
                    self.currentRenderedEditedImage = nil
                    self.resetZoom(animated: false)
                }

                if self.folderURL == exportFolderURL,
                   let newAsset = PhotoPairMerger.standaloneAsset(for: fileEntry) {
                    if !self.assets.contains(where: { $0.id == newAsset.id }) {
                        let previousSelectedID = self.currentAsset?.id
                        self.assets.append(newAsset)
                        PhotoPairMerger.sort(&self.assets)
                        if let previousSelectedID,
                           let updatedIndex = self.assets.firstIndex(where: { $0.id == previousSelectedID }) {
                            self.selectedIndex = updatedIndex
                        }
                        self.refreshSessionSummary()
                    }

                    if stillViewingSource,
                       let targetIndex = self.assets.firstIndex(where: { $0.id == newAsset.id }) {
                        if self.filmstripFilter != .all,
                           !self.filteredFilmstripItems.contains(where: { $0.asset.id == newAsset.id }) {
                            self.filmstripFilter = .all
                        }
                        self.select(index: targetIndex)
                    }
                }

                self.isExportingEdit = false
                self.showToast(
                    icon: "checkmark.circle.fill",
                    text: "\(self.strings.editToastExported) \(outputURL.lastPathComponent)",
                    revealURL: outputURL,
                    durationSeconds: 5.0
                )
            } catch {
                self.isExportingEdit = false
                self.showToast(
                    icon: "exclamationmark.triangle.fill",
                    text: "\(self.strings.editToastExportFailed): \(error.localizedDescription)",
                    isWarning: true,
                    durationSeconds: 4.5
                )
            }
        }
    }

    // MARK: - AI Photo Coach

    var currentAICritique: AICoachCritique? {
        guard let id = currentAsset?.id else { return nil }
        return aiCritiquesByAssetID[id]
    }

    var currentAICoachProgress: AICoachRequestProgress? {
        currentAsset.flatMap { aiCoachProgressByAssetID[$0.id] }
    }

    var isLoadingAICoach: Bool {
        currentAICoachProgress != nil
    }

    func isLoadingAICoach(for asset: PhotoAsset) -> Bool {
        aiCoachProgressByAssetID[asset.id] != nil
    }

    var activeAICoachCount: Int {
        aiCoachProgressByAssetID.count
    }

    func selectFirstAnalyzingAIAsset() {
        let targetIndex: Int?
        if let currentID = currentAsset?.id, aiCoachProgressByAssetID[currentID] != nil {
            targetIndex = selectedIndex
        } else {
            targetIndex = assets.firstIndex { aiCoachProgressByAssetID[$0.id] != nil }
        }
        guard let targetIndex else { return }
        revealWidget(.aiCoach)
        if targetIndex != selectedIndex {
            select(index: targetIndex)
        }
    }

    var aiCoachErrorMessage: String? {
        currentAsset.flatMap { aiCoachErrorsByAssetID[$0.id] }
    }

    func hasAICritique(for asset: PhotoAsset) -> Bool {
        aiCritiquesByAssetID[asset.id] != nil
    }

    var hasConfiguredAICoach: Bool {
        switch aiCoachSettings.provider {
        case .gemini:
            return AICoachCredentialsStore.effectiveGeminiAPIKey(credentials: aiCredentials) != nil
        case .openAICompatible:
            let base = aiCoachSettings.openAIBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            return !base.isEmpty && !aiCoachSettings.activeModelName.isEmpty
        }
    }

    func updateAICoachSettings(_ settings: AICoachSettings, credentials: AICoachCredentials) {
        aiCoachSettings = settings
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: Self.aiCoachSettingsDefaultsKey)
        }
        aiCredentials = credentials
        aiCoachErrorsByAssetID.removeAll()
        Task {
            try? await aiCredentialsStore.saveCredentials(credentials)
        }
    }

    func requestAICoachCritique(forceRefresh: Bool = false) {
        guard let asset = currentAsset, let image = displayedImage else { return }

        revealWidget(.aiCoach)
        if isEditing {
            exitEditMode(commit: true)
        }

        if !forceRefresh,
           aiCritiquesByAssetID[asset.id] != nil || aiCoachProgressByAssetID[asset.id] != nil {
            return
        }

        if aiCoachSettings.provider == .gemini,
           AICoachCredentialsStore.effectiveGeminiAPIKey(credentials: aiCredentials) == nil {
            aiCoachErrorsByAssetID[asset.id] = strings.aiCoachMissingGeminiKeyPrompt
            isShowingAISettingsPopover = true
            return
        }

        aiCoachTasksByAssetID.removeValue(forKey: asset.id)?.cancel()
        let requestID = UUID()
        let requestFolderURL = folderURL?.standardizedFileURL
        let settingsSnapshot = aiCoachSettings
        aiCoachErrorsByAssetID.removeValue(forKey: asset.id)
        aiCoachProgressByAssetID[asset.id] = AICoachRequestProgress(
            requestID: requestID,
            stage: .preparing,
            startedAt: Date(),
            providerLabel: settingsSnapshot.activeProviderLabel
        )
        isPreviewingAICrop = false

        let targetAsset = asset
        let assetID = asset.id
        let metadataSnapshot = currentMetadata
        let reportSnapshot = currentCoachReport
        let visionSnapshot = currentVisionResult
        let credentialsSnapshot = aiCredentials
        let skillSnapshot = coachSkillLevel
        let languageSnapshot = resolvedLanguage

        aiCoachTasksByAssetID[assetID] = Task { [weak self] in
            guard let self else { return }
            defer {
                self.clearAICoachInFlightState(for: assetID, matching: requestID)
            }
            do {
                let critique = try await AICoachService.analyze(
                    cgImage: image,
                    metadata: metadataSnapshot,
                    offlineReport: reportSnapshot,
                    vision: visionSnapshot,
                    settings: settingsSnapshot,
                    credentials: credentialsSnapshot,
                    skillLevel: skillSnapshot,
                    language: languageSnapshot,
                    onStageChange: { [weak self] stage in
                        Task { @MainActor [weak self] in
                            guard let self,
                                  var progress = self.aiCoachProgressByAssetID[assetID],
                                  progress.requestID == requestID,
                                  stage > progress.stage else {
                                return
                            }
                            progress.stage = stage
                            self.aiCoachProgressByAssetID[assetID] = progress
                        }
                    }
                )
                guard !Task.isCancelled,
                      var progress = self.aiCoachProgressByAssetID[assetID],
                      progress.requestID == requestID,
                      self.folderURL?.standardizedFileURL == requestFolderURL,
                      self.assets.contains(where: { $0.id == assetID }) else {
                    return
                }
                progress.stage = .saving
                self.aiCoachProgressByAssetID[assetID] = progress
                self.aiCritiquesByAssetID[assetID] = critique
                if self.currentAsset?.id == assetID && critique.suggestedCrop != nil {
                    self.isPreviewingAICrop = true
                }
                try? await self.aiCoachStore.saveCritique(critique, for: targetAsset)
                self.aiCoachErrorsByAssetID.removeValue(forKey: assetID)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled,
                      self.aiCoachProgressByAssetID[assetID]?.requestID == requestID,
                      self.folderURL?.standardizedFileURL == requestFolderURL else {
                    return
                }
                self.aiCoachErrorsByAssetID[assetID] = error.localizedDescription
            }
        }
    }

    func cancelAICoachRequest() {
        guard let assetID = currentAsset?.id else { return }
        aiCoachTasksByAssetID.removeValue(forKey: assetID)?.cancel()
        aiCoachProgressByAssetID.removeValue(forKey: assetID)
    }

    private func clearAICoachInFlightState(for assetID: String, matching requestID: UUID) {
        guard aiCoachProgressByAssetID[assetID]?.requestID == requestID else { return }
        aiCoachTasksByAssetID.removeValue(forKey: assetID)
        aiCoachProgressByAssetID.removeValue(forKey: assetID)
    }

    private func cancelAllAICoachTasks() {
        for task in aiCoachTasksByAssetID.values {
            task.cancel()
        }
        aiCoachTasksByAssetID.removeAll()
        aiCoachProgressByAssetID.removeAll()
        aiCoachErrorsByAssetID.removeAll()
    }

    func applyAISuggestedCrop() {
        guard let aiCrop = currentAICritique?.suggestedCrop else { return }
        let existing = currentSavedEdit ?? .identity
        let baseCrop = existing.cropRect
        let composed = PhotoCoachCore.NormalizedRect(
            x: baseCrop.x + aiCrop.rect.x * baseCrop.width,
            y: baseCrop.y + aiCrop.rect.y * baseCrop.height,
            width: aiCrop.rect.width * baseCrop.width,
            height: aiCrop.rect.height * baseCrop.height
        )
        isPreviewingAICrop = false
        enterEditMode()
        draftEdit.aspectPreset = .free
        draftEdit.cropRect = composed
    }

    func handleKeyEvent(_ event: NSEvent) -> Bool {
        if let trashDialog = activeTrashConfirmation {
            switch event.keyCode {
            case ViewerKeyCode.space:
                guard !event.isARepeat else { return true }
                confirmTrashDialog(trashDialog)
                return true
            case ViewerKeyCode.escape:
                dismissTrashDialog()
                return true
            default:
                // Block background viewer shortcuts while the delete dialog is open.
                return true
            }
        }

        if isShowingAISettingsPopover {
            return false
        }

        if isEditing {
            if isExportingEdit {
                return true
            }
            switch event.keyCode {
            case ViewerKeyCode.keyReturn, ViewerKeyCode.keypadEnter:
                confirmEditModeAndExportCopy()
                return true
            case ViewerKeyCode.keyE:
                exitEditMode(commit: true)
                return true
            case ViewerKeyCode.escape:
                exitEditMode(commit: false)
                return true
            case ViewerKeyCode.keyBackslash:
                isPeekingOriginal.toggle()
                return true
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
            default:
                return false
            }
        }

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
        case ViewerKeyCode.keyC:
            toggleLeftSidebar()
            return true
        case ViewerKeyCode.keyI:
            toggleRightSidebar()
            return true
        case ViewerKeyCode.keyJ:
            toggleZebraOverlay()
            return true
        case ViewerKeyCode.keyG:
            toggleGridOverlay()
            return true
        case ViewerKeyCode.keyF:
            zoomToPrimarySubject()
            return true
        case ViewerKeyCode.keyV:
            toggleVisionOverlay()
            return true
        case ViewerKeyCode.keyE:
            enterEditMode()
            return true
        case ViewerKeyCode.keyA:
            requestAICoachCritique()
            return true
        case ViewerKeyCode.keyBackslash:
            if currentHasEdits {
                isPeekingOriginal.toggle()
                return true
            }
            return false
        case ViewerKeyCode.keyP:
            togglePickCurrent()
            return true
        case ViewerKeyCode.keyX:
            toggleRejectCurrent()
            return true
        case ViewerKeyCode.keyU:
            clearFlagCurrent()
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
