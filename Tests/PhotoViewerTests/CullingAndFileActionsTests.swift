import Foundation
import MediaEngine
import PhotoCoachCore
import XCTest

final class CullingAndFileActionsTests: XCTestCase {
    private var tempRoot: URL!
    private var photoDir: URL!
    private var storeDir: URL!
    private var trashedCleanupURLs: [URL] = []

    override func setUpWithError() throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("PhotoViewerCullingTests-\(UUID().uuidString)", isDirectory: true)
        photoDir = tempRoot.appendingPathComponent("Shoot", isDirectory: true)
        storeDir = tempRoot.appendingPathComponent("Sessions", isDirectory: true)
        try FileManager.default.createDirectory(at: photoDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: storeDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        for url in trashedCleanupURLs {
            try? FileManager.default.removeItem(at: url)
        }
        trashedCleanupURLs.removeAll()
        if let tempRoot {
            try? FileManager.default.removeItem(at: tempRoot)
        }
    }

    func testCullingStorePersistsAndReloadsFlagsWithoutTouchingPhotoFolder() async throws {
        let store = CullingStore(baseDirectory: storeDir)
        let img1 = photoDir.appendingPathComponent("IMG_001.JPG")
        try Data("a".utf8).write(to: img1)

        let beforeFiles = try FileManager.default.contentsOfDirectory(atPath: photoDir.path)
        XCTAssertEqual(beforeFiles, ["IMG_001.JPG"])

        _ = try await store.setFlag(.pick, for: "asset-1", in: photoDir)
        _ = try await store.setFlag(.reject, for: "asset-2", in: photoDir)
        _ = try await store.setFlag(.unflagged, for: "asset-2", in: photoDir)

        let reloaded = await store.loadState(for: photoDir)
        XCTAssertEqual(reloaded.flag(for: "asset-1"), .pick)
        XCTAssertEqual(reloaded.flag(for: "asset-2"), .unflagged)
        XCTAssertEqual(reloaded.picksCount, 1)
        XCTAssertEqual(reloaded.rejectsCount, 0)

        let afterFiles = try FileManager.default.contentsOfDirectory(atPath: photoDir.path)
        XCTAssertEqual(afterFiles, ["IMG_001.JPG"], "Photo folder must stay completely clean")

        let sessionFiles = try FileManager.default.contentsOfDirectory(atPath: storeDir.path)
        XCTAssertEqual(sessionFiles.count, 1)
    }

    func testFileActionsCopiesPicksToSelectedWithoutOverwriting() throws {
        let rawURL = photoDir.appendingPathComponent("DSC001.ARW")
        let jpgURL = photoDir.appendingPathComponent("DSC001.JPG")
        try Data("raw-content".utf8).write(to: rawURL)
        try Data("jpg-content".utf8).write(to: jpgURL)

        let asset = PhotoAsset(
            id: "pair-1",
            displayName: "DSC001",
            rawURL: rawURL,
            jpegURL: jpgURL,
            primaryKind: .raw,
            fileSizeBytes: 22,
            modificationDate: nil
        )

        let firstExport = try FileActionsService.copyToSelectedSubfolder(assets: [asset], in: photoDir)
        XCTAssertEqual(firstExport.copiedFileCount, 2)
        XCTAssertEqual(firstExport.skippedExistingCount, 0)
        XCTAssertTrue(firstExport.failures.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: firstExport.destinationFolderURL.appendingPathComponent("DSC001.ARW").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: firstExport.destinationFolderURL.appendingPathComponent("DSC001.JPG").path))

        // Running export again must skip existing files instead of overwriting.
        let secondExport = try FileActionsService.copyToSelectedSubfolder(assets: [asset], in: photoDir)
        XCTAssertEqual(secondExport.copiedFileCount, 0)
        XCTAssertEqual(secondExport.skippedExistingCount, 2)
        XCTAssertTrue(secondExport.failures.isEmpty)
    }

    func testFileActionsMovesBothFilesOfRawJpegPairToTrash() throws {
        let rawURL = photoDir.appendingPathComponent("DEL001.ARW")
        let jpgURL = photoDir.appendingPathComponent("DEL001.JPG")
        try Data("raw-del".utf8).write(to: rawURL)
        try Data("jpg-del".utf8).write(to: jpgURL)

        let asset = PhotoAsset(
            id: "del-pair-1",
            displayName: "DEL001",
            rawURL: rawURL,
            jpegURL: jpgURL,
            primaryKind: .raw,
            fileSizeBytes: 14,
            modificationDate: nil
        )

        let result = FileActionsService.moveToTrash(assets: [asset])
        trashedCleanupURLs.append(contentsOf: result.trashedResultURLs)

        XCTAssertEqual(result.trashedAssetIDs, ["del-pair-1"])
        XCTAssertEqual(result.trashedFileCount, 2)
        XCTAssertTrue(result.failures.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: rawURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: jpgURL.path))
    }

    func testRemovingLastAssetDeletesEmptyStoreFilesAndDoesNotCreateMissingOnes() async throws {
        let fm = FileManager.default
        let editsDir = tempRoot.appendingPathComponent("Edits", isDirectory: true)
        let cullingStore = CullingStore(baseDirectory: storeDir)
        let editStore = EditStore(baseDirectory: editsDir)

        // Removing from a folder with no persisted files must not create empty JSON files.
        _ = try await cullingStore.removeAssets(["missing-1"], in: photoDir)
        _ = try await editStore.removeAssets(["missing-1"], in: photoDir)
        let emptySessions = (try? fm.contentsOfDirectory(atPath: storeDir.path)) ?? []
        let emptyEdits = (try? fm.contentsOfDirectory(atPath: editsDir.path)) ?? []
        XCTAssertTrue(emptySessions.isEmpty)
        XCTAssertTrue(emptyEdits.isEmpty)

        // Persist one entry in each store, then remove it -> empty JSON files must be deleted.
        _ = try await cullingStore.setFlag(.pick, for: "asset-1", in: photoDir)
        _ = try await editStore.setEdit(PhotoEditParams(quarterTurnsClockwise: 1), for: "asset-1", in: photoDir)
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: storeDir.path).count, 1)
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: editsDir.path).count, 1)

        _ = try await cullingStore.removeAssets(["asset-1"], in: photoDir)
        _ = try await editStore.removeAssets(["asset-1"], in: photoDir)
        XCTAssertTrue(try fm.contentsOfDirectory(atPath: storeDir.path).isEmpty)
        XCTAssertTrue(try fm.contentsOfDirectory(atPath: editsDir.path).isEmpty)
    }
}
