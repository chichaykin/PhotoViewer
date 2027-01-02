import Foundation
import MediaEngine
import PhotoCoachCore
import XCTest

final class LastViewedLocationTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PhotoViewerLastViewedTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
    }

    func testCodableRoundTripWithStandalonePairAndNilAsset() throws {
        let folder = tempDir.standardizedFileURL
        let standaloneURL = folder.appendingPathComponent("SOLO.JPG")
        let pairRawURL = folder.appendingPathComponent("PAIR.ARW")
        let pairJpegURL = folder.appendingPathComponent("PAIR.JPG")

        let standalone = PhotoAsset(
            id: "\(folder.path)/solo.jpg",
            displayName: "SOLO.JPG",
            rawURL: nil,
            jpegURL: standaloneURL,
            primaryKind: .jpeg,
            fileSizeBytes: 123,
            modificationDate: nil
        )
        let paired = PhotoAsset(
            id: "\(folder.path)/pair::pair",
            displayName: "PAIR",
            rawURL: pairRawURL,
            jpegURL: pairJpegURL,
            primaryKind: .raw,
            fileSizeBytes: 456,
            modificationDate: nil
        )

        let encoder = JSONEncoder()
        let decoder = JSONDecoder()

        for asset in [Optional(standalone), Optional(paired), nil] {
            let location = LastViewedLocation(
                folderURL: folder,
                scannedRecursively: asset == nil ? false : true,
                selectedAsset: asset
            )
            let data = try encoder.encode(location)
            let decoded = try decoder.decode(LastViewedLocation.self, from: data)
            XCTAssertEqual(decoded, location)
            XCTAssertEqual(decoded.folderURL, folder)
        }
    }

    func testResolveInitialIndexExactAndFallbackMatches() {
        let folder = tempDir.standardizedFileURL
        let aURL = folder.appendingPathComponent("A.JPG")
        let bRawURL = folder.appendingPathComponent("B.ARW")
        let bJpegURL = folder.appendingPathComponent("B.JPG")
        let cURL = folder.appendingPathComponent("C.JPG")

        let assetA = PhotoAsset(
            id: "\(folder.path)/a.jpg",
            displayName: "A.JPG",
            rawURL: nil,
            jpegURL: aURL,
            primaryKind: .jpeg,
            fileSizeBytes: 1,
            modificationDate: nil
        )
        let assetBPair = PhotoAsset(
            id: "\(folder.path)/b::pair",
            displayName: "B",
            rawURL: bRawURL,
            jpegURL: bJpegURL,
            primaryKind: .raw,
            fileSizeBytes: 2,
            modificationDate: nil
        )
        let assetBStandalone = PhotoAsset(
            id: "\(folder.path)/b.jpg",
            displayName: "B.JPG",
            rawURL: nil,
            jpegURL: bJpegURL,
            primaryKind: .jpeg,
            fileSizeBytes: 2,
            modificationDate: nil
        )
        let assetC = PhotoAsset(
            id: "\(folder.path)/c.jpg",
            displayName: "C.JPG",
            rawURL: nil,
            jpegURL: cURL,
            primaryKind: .jpeg,
            fileSizeBytes: 3,
            modificationDate: nil
        )

        // Empty assets always return nil.
        let savedPair = LastViewedLocation(folderURL: folder, scannedRecursively: true, selectedAsset: assetBPair)
        XCTAssertNil(savedPair.resolveInitialIndex(in: []))

        // Exact match by selectedAssetID.
        XCTAssertEqual(savedPair.resolveInitialIndex(in: [assetA, assetBPair, assetC]), 1)

        // Pair split into standalone JPEG: falls back to selectedFilePaths.
        XCTAssertEqual(savedPair.resolveInitialIndex(in: [assetA, assetBStandalone, assetC]), 1)

        // Standalone JPEG merged into RAW+JPEG pair: falls back to selectedFilePaths.
        let savedStandalone = LastViewedLocation(folderURL: folder, scannedRecursively: true, selectedAsset: assetBStandalone)
        XCTAssertEqual(savedStandalone.resolveInitialIndex(in: [assetA, assetBPair, assetC]), 1)

        // Missing asset falls back to fallbackSelectionID, then to 0.
        XCTAssertEqual(
            savedPair.resolveInitialIndex(in: [assetA, assetC], fallbackSelectionID: assetC.id),
            1
        )
        XCTAssertEqual(
            savedPair.resolveInitialIndex(in: [assetA, assetC], fallbackSelectionID: "nonexistent"),
            0
        )
        XCTAssertEqual(savedPair.resolveInitialIndex(in: [assetA, assetC]), 0)
    }

    func testEndToEndRestoreWithRecursiveAndNonRecursiveScans() throws {
        let sub = tempDir.appendingPathComponent("Day1", isDirectory: true)
        let nested = sub.appendingPathComponent("Nested", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)

        try Data("a".utf8).write(to: tempDir.appendingPathComponent("ROOT_1.JPG"))
        try Data("b".utf8).write(to: tempDir.appendingPathComponent("ROOT_2.JPG"))
        let nestedFile = nested.appendingPathComponent("DEEP_1.JPG")
        try Data("c".utf8).write(to: nestedFile)

        // Recursive folder open restores exact photo inside nested subfolder.
        let initialFolderScan = try FolderScanner.scan(opening: tempDir, includeSubfolders: nil)
        XCTAssertTrue(initialFolderScan.scannedRecursively)
        XCTAssertEqual(initialFolderScan.assets.count, 3)

        let deepAsset = try XCTUnwrap(initialFolderScan.assets.first { $0.contains(fileURL: nestedFile) })
        let savedRecursive = LastViewedLocation(
            folderURL: initialFolderScan.folderURL,
            scannedRecursively: initialFolderScan.scannedRecursively,
            selectedAsset: deepAsset
        )

        let restoredFolderScan = try FolderScanner.scan(
            opening: savedRecursive.folderURL,
            includeSubfolders: savedRecursive.scannedRecursively
        )
        XCTAssertEqual(restoredFolderScan.assets.count, 3)
        let restoredDeepIndex = try XCTUnwrap(
            savedRecursive.resolveInitialIndex(
                in: restoredFolderScan.assets,
                fallbackSelectionID: restoredFolderScan.initialSelectionID
            )
        )
        XCTAssertEqual(restoredFolderScan.assets[restoredDeepIndex].id, deepAsset.id)

        // Single-file open restores exact photo in parent dir without pulling in subfolder photos.
        let root2File = tempDir.appendingPathComponent("ROOT_2.JPG")
        let initialFileScan = try FolderScanner.scan(opening: root2File, includeSubfolders: nil)
        XCTAssertFalse(initialFileScan.scannedRecursively)
        XCTAssertEqual(initialFileScan.assets.count, 2)

        let root2Asset = try XCTUnwrap(initialFileScan.assets.first { $0.contains(fileURL: root2File) })
        let savedNonRecursive = LastViewedLocation(
            folderURL: initialFileScan.folderURL,
            scannedRecursively: initialFileScan.scannedRecursively,
            selectedAsset: root2Asset
        )

        let restoredFileScan = try FolderScanner.scan(
            opening: savedNonRecursive.folderURL,
            includeSubfolders: savedNonRecursive.scannedRecursively
        )
        XCTAssertEqual(restoredFileScan.assets.count, 2)
        XCTAssertFalse(restoredFileScan.assets.contains { $0.contains(fileURL: nestedFile) })
        let restoredRoot2Index = try XCTUnwrap(
            savedNonRecursive.resolveInitialIndex(
                in: restoredFileScan.assets,
                fallbackSelectionID: restoredFileScan.initialSelectionID
            )
        )
        XCTAssertEqual(restoredFileScan.assets[restoredRoot2Index].id, root2Asset.id)
    }
}
