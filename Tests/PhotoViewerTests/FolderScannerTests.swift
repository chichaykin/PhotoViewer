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
}
