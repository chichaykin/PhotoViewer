import Foundation
import PhotoCoachCore
import XCTest

final class LocalizationTests: XCTestCase {
    func testAppLanguageResolution() {
        XCTAssertEqual(AppLanguage.russian.resolve(preferredLanguages: ["en-US"]), .russian)
        XCTAssertEqual(AppLanguage.english.resolve(preferredLanguages: ["ru-RU"]), .english)
        XCTAssertEqual(AppLanguage.system.resolve(preferredLanguages: ["ru-RU", "en-US"]), .russian)
        XCTAssertEqual(AppLanguage.system.resolve(preferredLanguages: ["en-GB", "ru-RU"]), .english)
        XCTAssertEqual(AppLanguage.system.resolve(preferredLanguages: ["de-DE"]), .english)
        XCTAssertEqual(AppLanguage.system.resolve(preferredLanguages: []), .english)
    }

    func testBilingualEnumLabels() {
        XCTAssertEqual(SceneGenre.portrait.localizedName(in: .russian), "Портрет")
        XCTAssertEqual(SceneGenre.portrait.localizedName(in: .english), "Portrait")

        XCTAssertEqual(HistogramChannel.luminance.localizedName(in: .russian), "Яркость")
        XCTAssertEqual(HistogramChannel.luminance.localizedName(in: .english), "Luma")

        XCTAssertEqual(FilmstripFilter.picks.localizedName(in: .russian), "Лучшее")
        XCTAssertEqual(FilmstripFilter.picks.localizedName(in: .english), "Picks")

        XCTAssertEqual(CullingFlag.reject.localizedName(in: .russian), "Брак")
        XCTAssertEqual(CullingFlag.reject.localizedName(in: .english), "Reject")

        XCTAssertEqual(SensorCropPreset.auto.localizedName(in: .russian), "Авто (из EXIF)")
        XCTAssertEqual(SensorCropPreset.auto.localizedName(in: .english), "Auto (from EXIF)")
    }
}
