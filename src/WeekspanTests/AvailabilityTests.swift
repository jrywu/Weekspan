import SwiftUI
import UniformTypeIdentifiers
import WeekViewKit
import XCTest
@testable import Weekspan

@MainActor
final class AvailabilityTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Taipei")!
        return calendar
    }

    private func week(text: String = "Event", color: ColorRGBA = .placeholder, days count: Int = 5) -> BusyWeek {
        let monday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 21))!
        let days = (0..<count).map { calendar.date(byAdding: .day, value: $0, to: monday)! }
        func event(_ day: Int, _ from: Double, _ to: Double) -> CalendarEvent {
            CalendarEvent(id: "\(text)\(day)\(from)", title: text, location: text, notes: text,
                          start: monday.addingTimeInterval((Double(day) * 24 + from) * 3600),
                          end: monday.addingTimeInterval((Double(day) * 24 + to) * 3600),
                          isAllDay: to - from == 24, calendarID: text, calendarColor: color, calendarName: text)
        }
        return BusyWeek(events: [event(0, 9, 10.5), event(0, 10, 11.5), event(0, 14, 15), event(1, 10, 12), event(1, 19.5, 21),
                                 event(2, 0, 24), event(2, 9, 10), event(3, 11, 13.5), event(4, 13, 15)],
                        days: days, visibleHours: 8...18, calendar: calendar)
    }

    private func image(_ week: BusyWeek, _ language: String = "en_US", _ scheme: AppScheme = .bone,
                       _ direction: LayoutDirection = .leftToRight) throws -> AvailabilityImage {
        try XCTUnwrap(AvailabilityImage(week: week, locale: Locale(identifier: language), scheme: scheme, layoutDirection: direction))
    }

    private func pixels(_ image: AvailabilityImage) throws -> Data {
        let picture = try XCTUnwrap(UIImage(data: image.png)?.cgImage)
        return try XCTUnwrap(picture.dataProvider?.data as Data?)
    }

    func testPictureDependsOnlyOnTimes() throws {
        let secret = try image(week(text: "SECRET", color: ColorRGBA(red: 1, green: 0, blue: 0)))
        let plain = try image(week())
        XCTAssertEqual(try pixels(secret), try pixels(plain))
        XCTAssertNil(secret.png.range(of: Data("SECRET".utf8)))
        XCTAssertNotEqual(try pixels(plain), try pixels(image(BusyWeek(events: [], days: week().days.map(\.start),
                                                                         visibleHours: 8...21, calendar: calendar))))
    }

    func testSharedFileHasTheSameNameForEveryone() async throws {
        let picture = try image(week())
        let (name, data): (String, Data?) = try await withCheckedThrowingContinuation { result in
            _ = picture.itemProvider.loadFileRepresentation(for: .png) { url, _, error in
                if let url { result.resume(returning: (url.lastPathComponent, try? Data(contentsOf: url))) }
                else { result.resume(throwing: error ?? CocoaError(.fileNoSuchFile)) }
            }
        }
        XCTAssertEqual(name, "Availability.png")
        XCTAssertEqual(data, picture.png)
    }

    func testFileCarriesNoTextOrDates() throws {
        let png = try image(week()).png
        XCTAssertEqual(AvailabilityImage.fileName, "Availability.png")
        var types: [String] = []
        var offset = 8
        while offset + 8 <= png.count {
            let length = png[offset..<offset + 4].reduce(0) { $0 << 8 | Int($1) }
            types.append(String(decoding: png[offset + 4..<offset + 8], as: UTF8.self))
            offset += length + 12
        }
        XCTAssertEqual(types.last, "IEND")
        XCTAssertTrue(Set(types).isDisjoint(with: ["tEXt", "zTXt", "iTXt", "tIME"]), "\(types)")
        let source = try XCTUnwrap(CGImageSourceCreateWithData(png as CFData, nil))
        let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        for key in [kCGImagePropertyGPSDictionary, kCGImagePropertyIPTCDictionary, kCGImagePropertyMakerAppleDictionary] {
            XCTAssertNil(properties[key])
        }
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        XCTAssertNil(exif[kCGImagePropertyExifDateTimeOriginal])
        XCTAssertNil(exif[kCGImagePropertyExifUserComment])
    }

    func testSpokenTextNamesOnlyTimes() {
        let text = week(text: "SECRET").spokenText(locale: Locale(identifier: "en_US"))
            .replacingOccurrences(of: "\u{202F}", with: " ")
        let lines = text.components(separatedBy: "\n")
        XCTAssertEqual(lines.count, 6)
        XCTAssertEqual(lines[0], "Monday, December 21: Busy, 9:00 AM to 11:30 AM, 2:00 PM to 3:00 PM")
        XCTAssertEqual(lines[2], "Wednesday, December 23: Busy, All day, 9:00 AM to 10:00 AM")
        XCTAssertFalse(text.contains("SECRET"))
        let free = BusyWeek(events: [], days: [week().days[0].start], visibleHours: 8...18, calendar: calendar)
        XCTAssertTrue(free.spokenText(locale: Locale(identifier: "en_US")).hasPrefix("Monday, December 21: Free\n"))
    }

    func testDatesReadNaturally() {
        func dates(_ language: String, days: Int = 5) -> String {
            week(days: days).dateText(locale: Locale(identifier: language)).filter { !$0.isWhitespace }
        }
        XCTAssertEqual(dates("en_US"), "December21–25,2026")
        // iOS 18 writes the range with 至, later versions with a dash.
        XCTAssertTrue(["2026年12月21日–25日", "2026年12月21日至25日"].contains(dates("zh-Hans")), dates("zh-Hans"))
        XCTAssertEqual(dates("zh-Hant"), "2026年12月21日至25日")
        XCTAssertEqual(dates("ja", days: 1), "2026年12月21日月曜日")
        XCTAssertFalse(week().spokenText(locale: Locale(identifier: "zh-Hans")).contains("十二月21"))
    }

    func testEveryLanguageHasItsOwnText() {
        let keys = ["Share Availability", "My Availability", "Hidden calendars aren’t included.", "No calendars to share"]
        for key in keys {
            let texts = AppLanguage.allCases.filter { $0 != .system }.map { appText(key, locale: $0.locale) }
            XCTAssertEqual(Set(texts).count, 9, "\(texts)")
        }
        XCTAssertEqual(appText("Share", locale: Locale(identifier: "zh-Hant")), "分享")
    }

    func testPictures() throws {
        var pictures: [(String, AvailabilityImage)] = [
            ("dark", try image(week(), "en_US", .dusk)), ("paper", try image(week(), "en_US", .paper)),
            ("day", try image(week(days: 1))), ("3 days", try image(week(days: 3))), ("7 days", try image(week(days: 7))),
            ("right to left", try image(week(), "en_US", .bone, .rightToLeft))
        ]
        for language in AppLanguage.allCases where language != .system {
            pictures.append((language.rawValue, try image(week(), language.rawValue)))
        }
        for (name, picture) in pictures {
            let shot = XCTAttachment(image: try XCTUnwrap(UIImage(data: picture.png, scale: 3)))
            shot.name = "Availability \(name)"
            shot.lifetime = .keepAlways
            add(shot)
        }
        XCTAssertNotEqual(try pixels(image(week())), try pixels(image(week(), "en_US", .bone, .rightToLeft)))
    }
}
