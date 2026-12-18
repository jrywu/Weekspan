import XCTest
@testable import WeekViewKit

final class SchemeTests: XCTestCase {
    func testAutomaticAndExplicitSchemeResolution() {
        XCTAssertEqual(AppScheme.resolve(explicit: nil, appearance: .light), .bone)
        XCTAssertEqual(AppScheme.resolve(explicit: nil, appearance: .dark), .dusk)
        XCTAssertEqual(AppScheme.resolve(explicit: .paper, appearance: .dark), .paper)
        XCTAssertEqual(Set(AppScheme.allCases), [.bone, .dusk, .paper, .signal])
    }

    func testEventTextContrastAcrossSchemes() {
        for scheme in AppScheme.allCases {
            for hex in ["FFFFFF", "000000", "A7EE25", "177ACD", "FF6760", "FFB920", "AC49D1"] {
                let palette = EventPalette(color: ColorRGBA(hex: hex), scheme: scheme)
                XCTAssertGreaterThanOrEqual(palette.text.contrastRatio(with: palette.fill), 4.5)
            }
        }
    }

    func testSchemeTokenTable() {
        XCTAssertEqual(AppScheme.bone.tokens.ground.hex, "FFFFFF")
        XCTAssertEqual(AppScheme.dusk.tokens.now.hex, "F05C57")
        XCTAssertEqual(AppScheme.paper.tokens.label.hex, "6B6252")
        XCTAssertEqual(AppScheme.signal.tokens.rule.hex, "D6DBE2")
    }

    func testBrandAndEventTitleContrast() {
        XCTAssertGreaterThanOrEqual(DesignColor.ink.contrastRatio(with: DesignColor.acid), 14)
        let calendarColors = [
            ColorRGBA(hex: "007AFF"), ColorRGBA(hex: "FF3B30"), ColorRGBA(hex: "34C759"),
            ColorRGBA(hex: "FFCC00"), ColorRGBA(hex: "AF52DE"), ColorRGBA(hex: "8E8E93"),
        ]
        for color in calendarColors {
            XCTAssertGreaterThanOrEqual(EventTitleColor.forBackground(color).contrastRatio(with: color), 4.5)
        }
    }

    func testSpacingTypographyAndMotionTokens() {
        XCTAssertEqual(Spacing.scale, [4, 8, 12, 16, 24, 32, 44, 68])
        XCTAssertEqual(TypographyRole.allCases.count, 7)
        XCTAssertEqual(Motion.spanNavigationDuration, 0.24)
        XCTAssertEqual(Motion.reducedNavigationDuration, 0.16)
    }
}
