import CoreGraphics
import Foundation
import PhotoCoachCore

public actor PhotoAnalysisCache {
    private let maxMetadataEntries: Int
    private let maxHistogramEntries: Int
    private let maxVisionEntries: Int

    private var metadataCache: [String: PhotoMetadata] = [:]
    private var metadataOrder: [String] = []
    private var inFlightMetadata: [String: Task<PhotoMetadata, Never>] = [:]

    private var histogramCache: [String: HistogramAnalysisResult] = [:]
    private var histogramOrder: [String] = []
    private var inFlightHistograms: [String: Task<HistogramAnalysisResult?, Never>] = [:]

    private var visionCache: [String: VisionAnalysisResult] = [:]
    private var visionOrder: [String] = []
    private var inFlightVision: [String: Task<VisionAnalysisResult, Never>] = [:]

    public init(maxMetadataEntries: Int = 500, maxHistogramEntries: Int = 15, maxVisionEntries: Int = 15) {
        self.maxMetadataEntries = max(1, maxMetadataEntries)
        self.maxHistogramEntries = max(1, maxHistogramEntries)
        self.maxVisionEntries = max(1, maxVisionEntries)
    }

    public func cachedMetadata(for assetID: String) -> PhotoMetadata? {
        guard let value = metadataCache[assetID] else { return nil }
        touchOrder(assetID, in: &metadataOrder)
        return value
    }

    public func cachedHistogram(for assetID: String) -> HistogramAnalysisResult? {
        guard let value = histogramCache[assetID] else { return nil }
        touchOrder(assetID, in: &histogramOrder)
        return value
    }

    public func cachedVision(for assetID: String) -> VisionAnalysisResult? {
        guard let value = visionCache[assetID] else { return nil }
        touchOrder(assetID, in: &visionOrder)
        return value
    }

    public func metadata(for asset: PhotoAsset) async -> PhotoMetadata {
        let id = asset.id
        if let cached = metadataCache[id] {
            touchOrder(id, in: &metadataOrder)
            return cached
        }
        if let existing = inFlightMetadata[id] {
            return await existing.value
        }

        let task = Task.detached(priority: .userInitiated) { () -> PhotoMetadata in
            ExifReader.readMetadata(for: asset)
        }
        inFlightMetadata[id] = task
        let result = await task.value
        inFlightMetadata[id] = nil

        storeMetadata(result, for: id)
        return result
    }

    public func histogram(for assetID: String, image: CGImage) async -> HistogramAnalysisResult? {
        if let cached = histogramCache[assetID] {
            touchOrder(assetID, in: &histogramOrder)
            return cached
        }
        if let existing = inFlightHistograms[assetID] {
            return await existing.value
        }

        let task = Task.detached(priority: .utility) { () -> HistogramAnalysisResult? in
            if Task.isCancelled { return nil }
            return HistogramCalculator.calculate(from: image)
        }
        inFlightHistograms[assetID] = task
        let result = await task.value
        inFlightHistograms[assetID] = nil

        if let result {
            storeHistogram(result, for: assetID)
        }
        return result
    }

    public func vision(for assetID: String, image: CGImage) async -> VisionAnalysisResult {
        if let cached = visionCache[assetID] {
            touchOrder(assetID, in: &visionOrder)
            return cached
        }
        if let existing = inFlightVision[assetID] {
            return await existing.value
        }

        let task = Task.detached(priority: .utility) { () -> VisionAnalysisResult in
            if Task.isCancelled { return VisionAnalysisResult(subjects: []) }
            return VisionAnalyzer.analyze(cgImage: image)
        }
        inFlightVision[assetID] = task
        let result = await task.value
        inFlightVision[assetID] = nil

        storeVision(result, for: assetID)
        return result
    }

    public func invalidate(assetID: String) {
        inFlightMetadata[assetID]?.cancel()
        inFlightMetadata[assetID] = nil
        inFlightHistograms[assetID]?.cancel()
        inFlightHistograms[assetID] = nil
        inFlightVision[assetID]?.cancel()
        inFlightVision[assetID] = nil

        metadataCache[assetID] = nil
        metadataOrder.removeAll { $0 == assetID }
        histogramCache[assetID] = nil
        histogramOrder.removeAll { $0 == assetID }
        visionCache[assetID] = nil
        visionOrder.removeAll { $0 == assetID }
    }

    public func clear() {
        for task in inFlightMetadata.values {
            task.cancel()
        }
        inFlightMetadata.removeAll()

        for task in inFlightHistograms.values {
            task.cancel()
        }
        inFlightHistograms.removeAll()

        for task in inFlightVision.values {
            task.cancel()
        }
        inFlightVision.removeAll()

        metadataCache.removeAll()
        metadataOrder.removeAll()
        histogramCache.removeAll()
        histogramOrder.removeAll()
        visionCache.removeAll()
        visionOrder.removeAll()
    }

    private func storeMetadata(_ metadata: PhotoMetadata, for id: String) {
        metadataCache[id] = metadata
        touchOrder(id, in: &metadataOrder)
        while metadataOrder.count > maxMetadataEntries {
            let evicted = metadataOrder.removeFirst()
            metadataCache[evicted] = nil
        }
    }

    private func storeHistogram(_ result: HistogramAnalysisResult, for id: String) {
        histogramCache[id] = result
        touchOrder(id, in: &histogramOrder)
        while histogramOrder.count > maxHistogramEntries {
            let evicted = histogramOrder.removeFirst()
            histogramCache[evicted] = nil
        }
    }

    private func storeVision(_ result: VisionAnalysisResult, for id: String) {
        visionCache[id] = result
        touchOrder(id, in: &visionOrder)
        while visionOrder.count > maxVisionEntries {
            let evicted = visionOrder.removeFirst()
            visionCache[evicted] = nil
        }
    }

    private func touchOrder(_ id: String, in order: inout [String]) {
        if let idx = order.firstIndex(of: id) {
            order.remove(at: idx)
        }
        order.append(id)
    }
}
