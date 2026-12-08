import XCTest
@testable import MealieModel

final class AppIconOptionTests: XCTestCase {
    private let appIconDefaultsKey = "mealie_app_icon"

    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: appIconDefaultsKey)
        super.tearDown()
    }

    func testFlameIsPrimaryWithNilAlternateIconName() {
        XCTAssertNil(AppIconOption.flame.iosIconName)
        XCTAssertEqual(AppIconOption.from(iosIconName: nil), .flame)
        XCTAssertEqual(AppIconOption.from(iosIconName: "UnknownIcon"), .flame)
    }

    func testAlternateIconsHaveUniqueNamesAndRoundTrip() {
        let alternates = AppIconOption.allCases.filter { $0 != .flame }
        XCTAssertEqual(alternates.count, 5)

        let names = alternates.compactMap(\.iosIconName)
        XCTAssertEqual(names.count, alternates.count)
        XCTAssertEqual(Set(names).count, alternates.count)

        for option in AppIconOption.allCases {
            XCTAssertEqual(AppIconOption.from(iosIconName: option.iosIconName), option)
            XCTAssertEqual(option.previewImageName, "AppIconPreview-\(option.rawValue)")
            XCTAssertFalse(option.displayName.isEmpty)
        }
    }

    func testAppSettingsPersistsSelectedAppIcon() {
        UserDefaults.standard.removeObject(forKey: appIconDefaultsKey)
        XCTAssertEqual(AppSettings.shared.appIcon, .flame)

        AppSettings.shared.appIcon = .cobalt
        XCTAssertEqual(AppSettings.shared.appIcon, .cobalt)

        AppSettings.shared.appIcon = .obsidian
        XCTAssertEqual(AppSettings.shared.appIcon, .obsidian)
    }
}
