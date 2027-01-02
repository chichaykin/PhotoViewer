import Foundation
import PhotoCoachCore
import XCTest

final class PhotoPairMergerTests: XCTestCase {
    func testPairsRawAndJpegIntoSingleAsset() {
        let dir = URL(fileURLWithPath: "/tmp/shoot")
        let rawEntry = FileEntry(url: dir.appendingPathComponent("DSC001.ARW"), fileSizeBytes: 25_000_000, modificationDate: Date(timeIntervalSince1970: 100))
        let jpgEntry = FileEntry(url: dir.appendingPathComponent("DSC001.JPG"), fileSizeBytes: 5_000_000, modificationDate: Date(timeIntervalSince1970: 120))

        let assets = PhotoPairMerger.merge(entries: [rawEntry, jpgEntry])

        XCTAssertEqual(assets.count, 1)
        let asset = assets[0]
        XCTAssertTrue(asset.isPairedRawAndJpeg)
        XCTAssertEqual(asset.displayName, "DSC001")
        XCTAssertEqual(asset.displayURL.lastPathComponent, "DSC001.JPG")
        XCTAssertEqual(asset.metadataURL.lastPathComponent, "DSC001.ARW")
        XCTAssertEqual(asset.badgeLabel, "RAW+JPG")
        XCTAssertEqual(asset.fileSizeBytes, 30_000_000)
        XCTAssertFalse(asset.displaysRawFile)
        XCTAssertEqual(asset.modificationDate, Date(timeIntervalSince1970: 120))
    }

    func testCaseInsensitivePairingAndHeicSupport() {
        let dir = URL(fileURLWithPath: "/tmp/shoot")
        let rawEntry = FileEntry(url: dir.appendingPathComponent("img_01.CR3"), fileSizeBytes: 20_000_000)
        let jpegEntry = FileEntry(url: dir.appendingPathComponent("IMG_01.jpeg"), fileSizeBytes: 4_000_000)
        let heicRaw = FileEntry(url: dir.appendingPathComponent("portrait.DNG"), fileSizeBytes: 18_000_000)
        let heicEntry = FileEntry(url: dir.appendingPathComponent("portrait.heic"), fileSizeBytes: 2_000_000)

        let assets = PhotoPairMerger.merge(entries: [rawEntry, jpegEntry, heicRaw, heicEntry])

        XCTAssertEqual(assets.count, 2)
        XCTAssertEqual(assets[0].badgeLabel, "RAW+JPG")
        XCTAssertEqual(assets[1].badgeLabel, "RAW+HEIC")
    }

    func testKeepsTwoNonRawFilesWithSameStemSeparate() {
        let dir = URL(fileURLWithPath: "/tmp/shoot")
        let pngEntry = FileEntry(url: dir.appendingPathComponent("shot.png"), fileSizeBytes: 3_000_000)
        let jpgEntry = FileEntry(url: dir.appendingPathComponent("shot.jpg"), fileSizeBytes: 1_500_000)

        let assets = PhotoPairMerger.merge(entries: [pngEntry, jpgEntry])

        XCTAssertEqual(assets.count, 2)
        XCTAssertFalse(assets[0].isPairedRawAndJpeg)
        XCTAssertFalse(assets[1].isPairedRawAndJpeg)
    }

    func testNaturalNumericSortingAndUnsupportedFiltering() {
        let dir = URL(fileURLWithPath: "/tmp/shoot")
        let entries = [
            FileEntry(url: dir.appendingPathComponent("IMG_10.JPG")),
            FileEntry(url: dir.appendingPathComponent("notes.txt")),
            FileEntry(url: dir.appendingPathComponent("IMG_2.JPG")),
            FileEntry(url: dir.appendingPathComponent("clip.mov")),
            FileEntry(url: dir.appendingPathComponent("IMG_1.JPG")),
            FileEntry(url: dir.appendingPathComponent("IMG_1.xmp"))
        ]

        let assets = PhotoPairMerger.merge(entries: entries)

        XCTAssertEqual(assets.map(\.displayName), ["IMG_1.JPG", "IMG_2.JPG", "IMG_10.JPG"])
    }

    func testEditedCopiesSortImmediatelyAfterOriginal() {
        let dir = URL(fileURLWithPath: "/tmp/shoot")

        // Standalone JPEG with edited copies
        let standaloneEntries = [
            FileEntry(url: dir.appendingPathComponent("IMG_1234_edited_10.jpg")),
            FileEntry(url: dir.appendingPathComponent("IMG_1235.JPG")),
            FileEntry(url: dir.appendingPathComponent("IMG_1234_edited.jpg")),
            FileEntry(url: dir.appendingPathComponent("IMG_1234.JPG")),
            FileEntry(url: dir.appendingPathComponent("IMG_1234_edited_2.jpg"))
        ]
        let standaloneAssets = PhotoPairMerger.merge(entries: standaloneEntries)
        XCTAssertEqual(
            standaloneAssets.map(\.displayName),
            ["IMG_1234.JPG", "IMG_1234_edited.jpg", "IMG_1234_edited_2.jpg", "IMG_1234_edited_10.jpg", "IMG_1235.JPG"]
        )

        // RAW+JPEG pair with edited copies
        let pairEntries = [
            FileEntry(url: dir.appendingPathComponent("DSC001_edited_2.jpg")),
            FileEntry(url: dir.appendingPathComponent("DSC002.JPG")),
            FileEntry(url: dir.appendingPathComponent("DSC001.ARW")),
            FileEntry(url: dir.appendingPathComponent("DSC001.JPG")),
            FileEntry(url: dir.appendingPathComponent("DSC001_edited.jpg"))
        ]
        let pairAssets = PhotoPairMerger.merge(entries: pairEntries)
        XCTAssertEqual(
            pairAssets.map(\.displayName),
            ["DSC001", "DSC001_edited.jpg", "DSC001_edited_2.jpg", "DSC002.JPG"]
        )

        // Same stem with different extensions and edited copy
        let sameStemEntries = [
            FileEntry(url: dir.appendingPathComponent("shot_edited.jpg")),
            FileEntry(url: dir.appendingPathComponent("shot.png")),
            FileEntry(url: dir.appendingPathComponent("shot.jpg"))
        ]
        let sameStemAssets = PhotoPairMerger.merge(entries: sameStemEntries)
        XCTAssertEqual(
            sameStemAssets.map(\.displayName),
            ["shot.jpg", "shot.png", "shot_edited.jpg"]
        )
    }
}
