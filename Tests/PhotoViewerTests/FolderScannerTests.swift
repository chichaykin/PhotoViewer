import Foundation
import MediaEngine
import XCTest

final class FolderScannerTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PhotoViewerFolderScannerTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        try Data("raw".utf8).write(to: tempDir.appendingPathComponent("IMG_1.ARW"))
        try Data("jpg".utf8).write(to: tempDir.appendingPathComponent("IMG_1.JPG"))
        try Data("png".utf8).write(to: tempDir.appendingPathComponent("IMG_2.PNG"))
        try Data("hidden".utf8).write(to: tempDir.appendingPathComponent(".hidden.jpg"))
        try Data("text".utf8).write(to: tempDir.appendingPathComponent("notes.txt"))
    }

    override func tearDownWithError() throws {
        if let tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
    }

    func testScanOpeningRawFileSelectsMergedPair() throws {
        let rawURL = tempDir.appendingPathComponent("IMG_1.ARW")
        let result = try FolderScanner.scan(opening: rawURL)

        XCTAssertEqual(result.folderURL.standardizedFileURL.path, tempDir.standardizedFileURL.path)
        XCTAssertEqual(result.assets.count, 2)
        XCTAssertEqual(result.assets[0].displayName, "IMG_1")
        XCTAssertTrue(result.assets[0].isPairedRawAndJpeg)
        XCTAssertEqual(result.assets[1].displayName, "IMG_2.PNG")
        XCTAssertEqual(result.initialSelectionID, result.assets[0].id)
    }

    func testScanOpeningFolderSelectsFirstAsset() throws {
        let result = try FolderScanner.scan(opening: tempDir)

        XCTAssertEqual(result.assets.count, 2)
        XCTAssertEqual(result.initialSelectionID, result.assets.first?.id)
    }

    func testScanEmptyFolderReturnsEmptyList() throws {
        let emptyDir = tempDir.appendingPathComponent("Empty", isDirectory: true)
        try FileManager.default.createDirectory(at: emptyDir, withIntermediateDirectories: true)

        let result = try FolderScanner.scan(opening: emptyDir)
        XCTAssertTrue(result.assets.isEmpty)
        XCTAssertNil(result.initialSelectionID)
    }

    func testScanOpeningFolderRecursivelyIncludesSubfoldersAndKeepsGrouping() throws {
        let day1 = tempDir.appendingPathComponent("Day1", isDirectory: true)
        let day2 = tempDir.appendingPathComponent("Day2", isDirectory: true)
        let nested = day2.appendingPathComponent("Nested", isDirectory: true)
        let hiddenDir = tempDir.appendingPathComponent(".hiddenDir", isDirectory: true)

        for dir in [day1, day2, nested, hiddenDir] {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        try Data("raw".utf8).write(to: day1.appendingPathComponent("SHOT_1.ARW"))
        try Data("jpg".utf8).write(to: day1.appendingPathComponent("SHOT_1.JPG"))
        try Data("jpg2".utf8).write(to: day2.appendingPathComponent("SHOT_1.JPG"))
        try Data("png2".utf8).write(to: nested.appendingPathComponent("SHOT_2.PNG"))
        try Data("secret".utf8).write(to: hiddenDir.appendingPathComponent("secret.jpg"))

        let result = try FolderScanner.scan(opening: tempDir)

        // Expect: root (IMG_1 pair, IMG_2.PNG), Day1 (SHOT_1 pair), Day2 (SHOT_1.JPG), Day2/Nested (SHOT_2.PNG)
        XCTAssertEqual(result.assets.count, 5)
        XCTAssertFalse(result.assets.contains(where: { $0.displayName.contains("secret") }))

        let day1Pair = result.assets.first(where: { $0.displayURL.deletingLastPathComponent().lastPathComponent == "Day1" })
        XCTAssertEqual(day1Pair?.isPairedRawAndJpeg, true)

        let day2Shot = result.assets.first(where: { $0.displayURL.deletingLastPathComponent().lastPathComponent == "Day2" })
        XCTAssertEqual(day2Shot?.isPairedRawAndJpeg, false)
        XCTAssertEqual(day2Shot?.displayName, "SHOT_1.JPG")

        let nestedShot = result.assets.first(where: { $0.displayURL.deletingLastPathComponent().lastPathComponent == "Nested" })
        XCTAssertEqual(nestedShot?.displayName, "SHOT_2.PNG")

        // Verify subfolder grouping order: root -> Day1 -> Day2 -> Day2/Nested
        let relativeParents = result.assets.map { $0.displayURL.deletingLastPathComponent().lastPathComponent }
        XCTAssertEqual(relativeParents.suffix(3), ["Day1", "Day2", "Nested"])
    }

    func testScanOpeningSingleFileStaysInImmediateDirectoryByDefault() throws {
        let sub = tempDir.appendingPathComponent("Subfolder", isDirectory: true)
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        try Data("sub".utf8).write(to: sub.appendingPathComponent("DEEP.JPG"))

        let fileInRoot = tempDir.appendingPathComponent("IMG_2.PNG")
        let result = try FolderScanner.scan(opening: fileInRoot)

        XCTAssertEqual(result.assets.count, 2)
        XCTAssertFalse(result.assets.contains(where: { $0.displayName == "DEEP.JPG" }))
        XCTAssertEqual(result.initialSelectionID, result.assets[1].id)
    }
}
