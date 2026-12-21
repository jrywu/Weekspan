# Weekspan

Weekspan is a free, ad-free iPhone and iPad calendar for iOS 18 and later. Choose the weekdays and hours you want to see. Events and calendar colors come from EventKit.

Open `src/Weekspan.xcodeproj` in Xcode, select the Weekspan scheme and run on an iOS simulator. Use synthetic events for development.

Run the shared tests with `swift test --package-path src/Weekspan/WeekViewKit --parallel`.

See the [Weekspan website](https://jrywu.github.io/Weekspan/), [privacy policy](https://jrywu.github.io/Weekspan/privacy/) and [support page](https://jrywu.github.io/Weekspan/support/).

## Dependencies and services

- The app and widgets use Apple frameworks and the local WeekViewKit package.
- Optional weather uses [MET Norway](https://api.met.no/weatherapi/locationforecast/2.0/documentation) for forecasts and [Open-Meteo](https://open-meteo.com/en/docs/geocoding-api) for place searches. The geocoder uses [GeoNames](https://www.geonames.org/) data.
- Only the WeekViewKit test target uses [SnapshotTesting](https://github.com/pointfreeco/swift-snapshot-testing). See the [package manifest](src/Weekspan/WeekViewKit/Package.swift) and [resolved dependencies](src/Weekspan/WeekViewKit/Package.resolved).

## License

Weekspan’s original source code, documentation and assets are available under the [BSD 3-Clause License](LICENSE). Third-party materials and data remain subject to their respective terms.
