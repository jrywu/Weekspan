import XCTest
@testable import WeekViewKit

/// Pins the launch crash fixed alongside this file: `AppGroup` used to call
/// `assertionFailure` when the shared container was unavailable, which traps in
/// every Debug build. Any build without the App Group entitlement — including
/// one produced by the `CODE_SIGNING_ALLOWED=NO` command in
/// `IMPLEMENTATION_PLAN_R2.md` §8.2 — died before its first frame.
///
/// A missing container is a degradation, not a failure: the cache behind it is
/// a render cache with no authority over EventKit (`R-SYNC-3`), and `R-ERR-1`
/// admits no state in which the app crashes rather than renders.
final class AppGroupTests: XCTestCase {
    func testContainerURL_whenContainerUnavailable_fallsBackInsteadOfTrapping() {
        let url = AppGroup.containerURL(resolvedBy: { _ in nil })

        var isDirectory: ObjCBool = false
        XCTAssertTrue(
            FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
            "The fallback must be a directory that exists, or every cache write throws"
        )
        XCTAssertTrue(isDirectory.boolValue)
    }

    func testContainerURL_prefersTheResolvedContainer() {
        let stub = URL(fileURLWithPath: "/tmp/weekspan-app-group-stub", isDirectory: true)

        XCTAssertEqual(AppGroup.containerURL(resolvedBy: { _ in stub }), stub)
    }

    func testContainerURL_resolvesAgainstTheSharedIdentifier() {
        var asked: [String] = []
        _ = AppGroup.containerURL(resolvedBy: { identifier in
            asked.append(identifier)
            return nil
        })

        XCTAssertEqual(
            asked, [AppGroup.identifier],
            "The app and the widget must resolve the same group or the widget reads an empty container"
        )
    }

    func testCacheFileURL_isNamedInsideTheContainer() {
        XCTAssertEqual(AppGroup.cacheFileURL.lastPathComponent, "event-cache.plist")
        XCTAssertEqual(
            AppGroup.cacheFileURL.deletingLastPathComponent().standardizedFileURL,
            AppGroup.containerURL.standardizedFileURL
        )
    }
}
