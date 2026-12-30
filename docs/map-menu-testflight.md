# Map menu release test plan

## Verification scope

On iOS 18.1 using an iPhone 16 Plus simulator, verify that an event with a saved location exposes the map menu, Apple Maps opens, Google Maps web fallback opens when its app is unavailable, and EventKit's native Edit and Done controls remain usable. Also check that an event without a usable location has no map menu.

## Prototype simulator trial: build 8

- Device and OS: iPhone 16 Plus simulator, iOS 18.1.
- Baseline: 2/2 checks passed.
- Build 8 prototype candidate: 5/5 checks passed.
- Apple Maps opened successfully.
- Google Maps web fallback opened in Safari.
- Opening through an installed Google Maps app was not verified.
- Exact coordinate pin placement was not verified.

These results describe the build 8 prototype simulator trial. They are not final TestFlight 1.0.4 validation results.

## Release record

- [Delivery milestone SCRUM-59](https://jrywjwu.atlassian.net/browse/SCRUM-59)
- [Branch record SCRUM-60](https://jrywjwu.atlassian.net/browse/SCRUM-60)
- Branch: `jrywu/weekspan-map-internal`.
- Marketing version: 1.0.4 for the Weekspan app and widget.
- Expected Xcode Cloud build number: 9.
