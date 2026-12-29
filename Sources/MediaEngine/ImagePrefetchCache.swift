import CoreGraphics
import Foundation
import PhotoCoachCore

public actor ImagePrefetchCache {
    private let maxFullEntries: Int
    private let maxThumbnailEntries: Int

    private var fullCache: [String: DecodedImageResult] = [:]
    private var fullOrder: [String] = []

    private var thumbnailCache: [String: CGImage] = [:]
    private var thumbnailOrder: [String] = []

    private var inFlightFull: [String: Task<DecodedImageResult?, Never>] = [:]
    private var inFlightThumbnails: [String: Task<CGImage?, Never>] = [:]
    private var activePrefetchTasks: [String: Task<Void, Never>] = [:]

    public init(maxFullEntries: Int = 9, maxThumbnailEntries: Int = 250) {
        self.maxFullEntries = max(1, maxFullEntries)
        self.maxThumbnailEntries = max(1, maxThumbnailEntries)
    }

    public func cachedFullImage(for assetID: String) -> DecodedImageResult? {
        guard let entry = fullCache[assetID] else { return nil }
        touchOrder(assetID, in: &fullOrder)
        return entry
    }

    public func fullImage(for asset: PhotoAsset) async -> DecodedImageResult? {
        let id = asset.id
        if let cached = fullCache[id] {
            touchOrder(id, in: &fullOrder)
            return cached
        }

        if let existingTask = inFlightFull[id] {
            return await existingTask.value
        }

        let url = asset.displayURL
        let isRaw = asset.displaysRawFile
        let task = Task.detached(priority: .userInitiated) { () -> DecodedImageResult? in
            if Task.isCancelled { return nil }
            return ImageDecoder.loadFullPreview(url: url, isRaw: isRaw)
        }
        inFlightFull[id] = task

        let result = await task.value
        inFlightFull[id] = nil

        if let result {
            storeFull(result, for: id)
        }
        return result
    }

    public func thumbnail(for asset: PhotoAsset) async -> CGImage? {
        let id = asset.id
        if let cached = thumbnailCache[id] {
            touchOrder(id, in: &thumbnailOrder)
            return cached
        }

        if let existingTask = inFlightThumbnails[id] {
            return await existingTask.value
        }

        let url = asset.displayURL
        let task = Task.detached(priority: .utility) { () -> CGImage? in
            if Task.isCancelled { return nil }
            return ImageDecoder.loadThumbnail(url: url)
        }
        inFlightThumbnails[id] = task

        let result = await task.value
        inFlightThumbnails[id] = nil

        if let result {
            storeThumbnail(result, for: id)
        }
        return result
    }

    public func prefetch(around index: Int, in assets: [PhotoAsset], radius: Int = 2) {
        guard !assets.isEmpty, assets.indices.contains(index), radius > 0 else { return }

        var desiredIDs: Set<String> = [assets[index].id]
        var targetIndices: [Int] = []
        for offset in 1...radius {
            let next = index + offset
            let prev = index - offset
            if assets.indices.contains(next) {
                targetIndices.append(next)
                desiredIDs.insert(assets[next].id)
            }
            if assets.indices.contains(prev) {
                targetIndices.append(prev)
                desiredIDs.insert(assets[prev].id)
            }
        }

        // Cancel prefetch work that fell outside the active window.
        for (assetID, task) in activePrefetchTasks where !desiredIDs.contains(assetID) {
            task.cancel()
            activePrefetchTasks[assetID] = nil
        }

        for targetIndex in targetIndices {
            let asset = assets[targetIndex]
            let assetID = asset.id
            if fullCache[assetID] != nil || activePrefetchTasks[assetID] != nil {
                continue
            }

            activePrefetchTasks[assetID] = Task { [weak self] in
                guard !Task.isCancelled, let self else { return }
                _ = await self.prefetchSingle(asset: asset)
                await self.removePrefetchTask(for: assetID)
            }
        }
    }

    public func invalidate(assetID: String) {
        activePrefetchTasks[assetID]?.cancel()
        activePrefetchTasks[assetID] = nil
        inFlightFull[assetID]?.cancel()
        inFlightFull[assetID] = nil
        inFlightThumbnails[assetID]?.cancel()
        inFlightThumbnails[assetID] = nil

        fullCache[assetID] = nil
        fullOrder.removeAll { $0 == assetID }
        thumbnailCache[assetID] = nil
        thumbnailOrder.removeAll { $0 == assetID }
    }

    public func clear() {
        for task in activePrefetchTasks.values {
            task.cancel()
        }
        activePrefetchTasks.removeAll()

        for task in inFlightFull.values {
            task.cancel()
        }
        inFlightFull.removeAll()

        for task in inFlightThumbnails.values {
            task.cancel()
        }
        inFlightThumbnails.removeAll()

        fullCache.removeAll()
        fullOrder.removeAll()
        thumbnailCache.removeAll()
        thumbnailOrder.removeAll()
    }

    private func prefetchSingle(asset: PhotoAsset) async -> DecodedImageResult? {
        let id = asset.id
        if let cached = fullCache[id] {
            touchOrder(id, in: &fullOrder)
            return cached
        }
        if let existingTask = inFlightFull[id] {
            return await existingTask.value
        }

        let url = asset.displayURL
        let isRaw = asset.displaysRawFile
        let task = Task.detached(priority: .low) { () -> DecodedImageResult? in
            if Task.isCancelled { return nil }
            return ImageDecoder.loadFullPreview(url: url, isRaw: isRaw)
        }
        inFlightFull[id] = task
        let result = await task.value
        inFlightFull[id] = nil

        if let result {
            storeFull(result, for: id)
        }
        return result
    }

    private func removePrefetchTask(for assetID: String) {
        activePrefetchTasks[assetID] = nil
    }

    private func storeFull(_ result: DecodedImageResult, for id: String) {
        fullCache[id] = result
        touchOrder(id, in: &fullOrder)
        while fullOrder.count > maxFullEntries {
            let evicted = fullOrder.removeFirst()
            fullCache[evicted] = nil
        }
    }

    private func storeThumbnail(_ image: CGImage, for id: String) {
        thumbnailCache[id] = image
        touchOrder(id, in: &thumbnailOrder)
        while thumbnailOrder.count > maxThumbnailEntries {
            let evicted = thumbnailOrder.removeFirst()
            thumbnailCache[evicted] = nil
        }
    }

    private func touchOrder(_ id: String, in order: inout [String]) {
        if let existing = order.firstIndex(of: id) {
            order.remove(at: existing)
        }
        order.append(id)
    }
}
