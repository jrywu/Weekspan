import SnapshotTesting
import XCTest
@testable import WeekViewKit

final class SchemeSnapshotTests: XCTestCase {
    func testSchemeTokens() {
        let dump = AppScheme.allCases.map { scheme in
            let tokens = scheme.tokens
            return "\(scheme.rawValue): \(tokens.ground.hex) \(tokens.rule.hex) \(tokens.label.hex) \(tokens.today.hex) \(tokens.now.hex)"
        }.joined(separator: "\n") + "\n"

        assertSnapshot(of: dump, as: .lines)
    }
}
