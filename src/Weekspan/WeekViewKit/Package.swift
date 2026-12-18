// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WeekViewKit",
    platforms: [
        // iOS 18 is the shipping floor — see IMPLEMENTATION_PLAN_R2.md §7.
        // It is also the version that introduces the dark and tinted app-icon
        // slots this project relies on (DESIGN_SPEC.md D-ICON-1).
        .iOS(.v18),
        // macOS is NOT a supported platform for the app (FUNCTIONAL_SPEC.md §16).
        // It is declared here only so `swift test` runs natively on the Mac,
        // without booting a simulator, since this package is EventKit-free.
        .macOS(.v14),
    ],
    products: [
        .library(name: "WeekViewKit", targets: ["WeekViewKit"]),
    ],
    dependencies: [
        .package(
            url: "https://github.com/pointfreeco/swift-snapshot-testing",
            from: "1.19.1"
        ),
    ],
    targets: [
        .target(
            name: "WeekViewKit",
            path: "Sources/WeekViewKit",
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ]
        ),
        .testTarget(
            name: "WeekViewKitTests",
            dependencies: [
                "WeekViewKit",
                .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
            ],
            path: "Tests/WeekViewKitTests",
            exclude: ["__Snapshots__"],
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ]
        ),
    ]
)
