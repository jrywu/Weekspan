import Foundation
import XCTest
import WeekViewKit

final class AppLanguageTests: XCTestCase {
    func testLanguagePreferenceRoundTripAndFallback() throws {
        let suite = "AppLanguageTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertEqual(AppLanguage.current(in: defaults), .system)
        for language in AppLanguage.allCases {
            defaults.set(language.rawValue, forKey: AppLanguage.key)
            XCTAssertEqual(AppLanguage.current(in: defaults), language)
            XCTAssertFalse(language.name.isEmpty)
            if language != .system {
                XCTAssertEqual(language.locale.language.languageCode?.identifier,
                               String(language.rawValue.prefix(2)))
            }
        }
        defaults.set("unsupported", forKey: AppLanguage.key)
        XCTAssertEqual(AppLanguage.current(in: defaults).locale, .autoupdatingCurrent)
    }
}
