import XCTest

final class PrivacyManifestTests: XCTestCase {
    func testBundledManifestMatchesWeatherDisclosures() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
        let manifest = try XCTUnwrap(plist as? [String: Any])
        XCTAssertEqual(manifest["NSPrivacyTracking"] as? Bool, false)
        let entries = try XCTUnwrap(manifest["NSPrivacyCollectedDataTypes"] as? [[String: Any]])
        // MET Norway logs coordinates alongside IP addresses. City search uses a separate provider.
        let linked = [
            "NSPrivacyCollectedDataTypeCoarseLocation": true,
            "NSPrivacyCollectedDataTypeOtherDiagnosticData": true,
            "NSPrivacyCollectedDataTypeSearchHistory": false
        ]
        XCTAssertEqual(entries.count, linked.count)
        for (type, expected) in linked {
            let entry = try XCTUnwrap(entries.first { $0["NSPrivacyCollectedDataType"] as? String == type }, type)
            XCTAssertEqual(entry["NSPrivacyCollectedDataTypeLinked"] as? Bool, expected, type)
            XCTAssertEqual(entry["NSPrivacyCollectedDataTypeTracking"] as? Bool, false, type)
            XCTAssertEqual(entry["NSPrivacyCollectedDataTypePurposes"] as? [String],
                           ["NSPrivacyCollectedDataTypePurposeAppFunctionality"], type)
        }
    }
}
