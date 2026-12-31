import XCTest
@testable import WeekViewKit

final class MapDirectionsTests: XCTestCase {
    func testTaipeiCityHallAddressIsEncodedForDirections() throws {
        let destination = try XCTUnwrap(MapDestination.make(address: "Taipei City Hall", coordinate: nil))
        let url = try XCTUnwrap(MapDirections.directionsURL(for: destination, application: .apple))
        let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))

        XCTAssertEqual(components.host, "maps.apple.com")
        XCTAssertEqual(components.percentEncodedQuery, "daddr=Taipei%20City%20Hall")
        XCTAssertEqual(components.queryItems?.first(where: { $0.name == "daddr" })?.value, "Taipei City Hall")
        XCTAssertNil(components.queryItems?.first(where: { $0.name == "saddr" }))
    }

    func testPlusCodeIsEncodedForBothProvidersAndRoundTrips() throws {
        let plusCode = "2HM7+6X Taipei"
        let destination = try XCTUnwrap(MapDestination.make(address: plusCode, coordinate: nil))

        for application in MapApplication.allCases {
            let url = try XCTUnwrap(MapDirections.directionsURL(for: destination, application: application))
            let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))

            XCTAssertEqual(components.percentEncodedQuery, "daddr=2HM7%2B6X%20Taipei")
            XCTAssertEqual(components.queryItems?.first(where: { $0.name == "daddr" })?.value, plusCode)
        }
    }

    func testAddressReservedCharactersAreEncodedForBothProvidersAndRoundTrip() throws {
        let address = "Taipei & Kaohsiung #2"
        let destination = try XCTUnwrap(MapDestination.make(address: address, coordinate: nil))

        for application in MapApplication.allCases {
            let url = try XCTUnwrap(MapDirections.directionsURL(for: destination, application: application))
            let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))

            XCTAssertEqual(components.percentEncodedQuery, "daddr=Taipei%20%26%20Kaohsiung%20%232")
            XCTAssertEqual(components.queryItems?.first(where: { $0.name == "daddr" })?.value, address)
        }
    }

    func testCoordinatesTakePrecedenceAndRemainPreciselyFormatted() throws {
        let coordinate = try XCTUnwrap(MapCoordinate(latitude: 25.0330, longitude: 121.5654))
        let destination = try XCTUnwrap(MapDestination.make(address: "Taipei City Hall", coordinate: coordinate))
        let url = try XCTUnwrap(MapDirections.directionsURL(for: destination, application: .google))
        let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))

        XCTAssertEqual(components.scheme, "comgooglemaps")
        XCTAssertEqual(components.queryItems?.first?.value, "25.033000,121.565400")
    }

    func testBlankAndLinkOnlyLocationsHaveNoDestination() {
        XCTAssertNil(MapDestination.make(address: "  \n", coordinate: nil))
        XCTAssertNil(MapDestination.make(address: "https://example.com/meeting", coordinate: nil))
    }

    func testAddressLinksAreRemovedBeforeRouting() throws {
        let destination = try XCTUnwrap(MapDestination.make(
            address: "Taipei City Hall https://example.com/meeting",
            coordinate: nil
        ))

        XCTAssertEqual(destination, .address("Taipei City Hall"))
    }

    func testProviderDefaultsAndUnavailableOverride() {
        XCTAssertEqual(MapApplication.resolved(override: nil, googleMapsAvailable: true), .google)
        XCTAssertEqual(MapApplication.resolved(override: nil, googleMapsAvailable: false), .apple)
        XCTAssertEqual(MapApplication.resolved(override: .apple, googleMapsAvailable: true), .apple)
        XCTAssertEqual(MapApplication.resolved(override: .google, googleMapsAvailable: false), .apple)
    }

    func testProviderSettingsAreHiddenUnlessGoogleMapsIsInstalled() {
        XCTAssertEqual(MapApplication.settingsChoices(googleMapsAvailable: false), [])
        XCTAssertEqual(MapApplication.settingsChoices(googleMapsAvailable: true), [.apple, .google])
    }

    func testUnavailableGoogleUsesAppleDirectlyAndKeepsNoFallback() throws {
        let destination = try XCTUnwrap(MapDestination.make(address: "Taipei City Hall", coordinate: nil))
        let plan = try XCTUnwrap(MapDirections.openPlan(
            for: destination,
            override: .google,
            googleMapsAvailable: false
        ))

        XCTAssertEqual(URLComponents(url: plan.primaryURL, resolvingAgainstBaseURL: false)?.host, "maps.apple.com")
        XCTAssertNil(plan.fallbackURL)
    }

    func testGoogleLaunchHasAppleDirectionsFallback() throws {
        let destination = try XCTUnwrap(MapDestination.make(address: "Taipei City Hall", coordinate: nil))
        let plan = try XCTUnwrap(MapDirections.openPlan(
            for: destination,
            override: nil,
            googleMapsAvailable: true
        ))

        XCTAssertEqual(plan.primaryURL.scheme, "comgooglemaps")
        XCTAssertEqual(URLComponents(url: try XCTUnwrap(plan.fallbackURL), resolvingAgainstBaseURL: false)?.host, "maps.apple.com")
    }

    func testAddressOnlyAppleOverrideKeepsAppleDirectionsWhenGoogleIsAvailable() throws {
        let destination = try XCTUnwrap(MapDestination.make(address: "Example Hall", coordinate: nil))
        XCTAssertEqual(destination, .address("Example Hall"))
        let plan = try XCTUnwrap(MapDirections.openPlan(
            for: destination,
            override: .apple,
            googleMapsAvailable: true
        ))

        XCTAssertEqual(URLComponents(url: plan.primaryURL, resolvingAgainstBaseURL: false)?.host, "maps.apple.com")
        XCTAssertEqual(URLComponents(url: plan.primaryURL, resolvingAgainstBaseURL: false)?.queryItems?.first?.value, "Example Hall")
        XCTAssertNil(plan.fallbackURL)
    }

    func testAddressOnlyDestinationDoesNotInventCoordinates() throws {
        let destination = try XCTUnwrap(MapDestination.make(address: "Example Hall", coordinate: nil))
        guard case .address(let address) = destination else {
            return XCTFail("Address-only events must stay address destinations.")
        }
        XCTAssertEqual(address, "Example Hall")
        let url = try XCTUnwrap(MapDirections.directionsURL(for: destination, application: .apple))
        XCTAssertEqual(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first?.value, "Example Hall")
    }

    func testCoordinateOnlyDestinationKeepsSavedCoordinatesWithoutAddress() throws {
        let coordinate = try XCTUnwrap(MapCoordinate(latitude: 25.0330, longitude: 121.5654))
        let destination = try XCTUnwrap(MapDestination.make(address: nil, coordinate: coordinate))
        XCTAssertEqual(destination, .coordinate(coordinate))
        let apple = try XCTUnwrap(MapDirections.openPlan(
            for: destination,
            override: .apple,
            googleMapsAvailable: true
        ))
        XCTAssertEqual(URLComponents(url: apple.primaryURL, resolvingAgainstBaseURL: false)?.host, "maps.apple.com")
        XCTAssertEqual(URLComponents(url: apple.primaryURL, resolvingAgainstBaseURL: false)?.queryItems?.first?.value, "25.033000,121.565400")
        XCTAssertNil(apple.fallbackURL)
        let google = try XCTUnwrap(MapDirections.openPlan(
            for: destination,
            override: nil,
            googleMapsAvailable: true
        ))
        XCTAssertEqual(google.primaryURL.scheme, "comgooglemaps")
        XCTAssertEqual(URLComponents(url: google.primaryURL, resolvingAgainstBaseURL: false)?.queryItems?.first?.value, "25.033000,121.565400")
        XCTAssertEqual(URLComponents(url: try XCTUnwrap(google.fallbackURL), resolvingAgainstBaseURL: false)?.host, "maps.apple.com")
    }
}
