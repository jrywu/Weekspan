import XCTest

final class LocalizedEditorStringsTests: XCTestCase {
    func testLocationAndAfterAreTranslatedInEveryLanguage() throws {
        for language in ["en", "zh-Hant", "zh-Hans", "ja", "ko", "de", "es", "fr", "pt-BR"] {
            let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"), language)
            let bundle = try XCTUnwrap(Bundle(path: path), language)
            for key in ["Location", "After"] {
                let value = bundle.localizedString(forKey: key, value: "missing", table: nil)
                XCTAssertNotEqual(value, "missing", "\(language) \(key)")
                if language != "en" { XCTAssertNotEqual(value, key, "\(language) \(key)") }
            }
        }
    }
}
