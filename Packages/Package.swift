// swift-tools-version: 6.4
import PackageDescription

// One package; each target is a layer, and lists the layers it may import (CLAUDE.md). The compiler
// refuses an import that would make a cycle, but can let one of an unlisted sibling through, so
// SwiftLint checks those. Targets are added when they have code.

// Declared before `package`: a manifest is top-level script code, and a global read before its
// declaration is silently empty rather than an error.

/// Swift 6 language mode plus the same upcoming features the app enables in Base.xcconfig.
/// Nonisolated by default: storage code runs on whatever actor calls it. A warning is an error,
/// but for deprecations, as in Base.xcconfig.
let strict: [SwiftSetting] = [
    .swiftLanguageMode(.v6),
    .enableUpcomingFeature("ExistentialAny"),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .treatAllWarnings(as: .error),
    .treatWarning("DeprecatedDeclaration", as: .warning),
]

/// UI targets: everything is main-actor isolated unless it says otherwise, matching the app.
let mainActorByDefault: [SwiftSetting] = strict + [.defaultIsolation(MainActor.self)]

let package = Package(
    name: "PlusPlusKit",
    platforms: [.iOS(.v27), .watchOS(.v27), .macOS(.v27)],
    products: [
        // `Session`, `Health`, `Reminders`, and `Calendars` ride in this product, so the app links
        // them with no change to the project.
        .library(
            name: "WorkoutStore",
            targets: ["WorkoutStore", "Health", "Reminders", "Calendars", "Session"],
        ),
        .library(name: "DesignSystem", targets: ["DesignSystem"]),
        // What the widget extension draws the Lock Screen card with. A widget keeps the whole of
        // each layer it links, so these hold only what the card uses.
        .library(name: "LockScreenCard", targets: ["ColorTokens", "LiveActivity"]),
    ],
    dependencies: [
        .package(url: "https://github.com/pointfreeco/swift-snapshot-testing", from: "1.19.4"),
    ],
    targets: [
        // The Live Activity's value, sent by the app and drawn by the widget extension.
        .target(name: "LiveActivity", swiftSettings: strict),
        // What a workout is and how it runs: domain types, rules, and naming, as values. It can't
        // import the store, so no rule depends on how anything is saved. Its enums' raw values and
        // built-in ids are what the store writes, though: `StoredValuesTests` pins them.
        .target(name: "WorkoutRules", dependencies: ["LiveActivity"], swiftSettings: strict),
        // The rules' values kept on disk, the one target that imports SwiftData.
        .target(name: "WorkoutStore", dependencies: ["WorkoutRules"], swiftSettings: strict),
        // Apple Health, the one target that imports HealthKit, so everything above it is tested
        // with no Health store.
        .target(name: "Health", dependencies: ["WorkoutRules"], swiftSettings: strict),
        // Reminders before a workout, the one target that imports UserNotifications, for the same
        // reason.
        .target(name: "Reminders", dependencies: ["WorkoutRules"], swiftSettings: strict),
        // The workouts coming in a calendar of the app's own, the one target that imports EventKit,
        // for the same reason.
        .target(name: "Calendars", dependencies: ["WorkoutRules"], swiftSettings: strict),
        // Observable state over the store, with no UI framework: the workout open and its
        // logged sets. Main-actor, as the screens that read it are.
        .target(
            name: "Session",
            dependencies: ["Calendars", "Health", "Reminders", "WorkoutStore"],
            swiftSettings: mainActorByDefault,
        ),
        .target(
            name: "ColorTokens",
            resources: [.process("Resources")],
            swiftSettings: mainActorByDefault,
        ),
        .target(
            name: "DesignSystem",
            dependencies: ["ColorTokens"],
            swiftSettings: mainActorByDefault,
        ),
        .testTarget(
            name: "WorkoutStoreTests",
            dependencies: ["WorkoutRules", "WorkoutStore"],
            // A store written by a shipped build, in the bundle for the same reason as the
            // snapshots' references below.
            resources: [.copy("Fixtures")],
            swiftSettings: strict,
        ),
        .testTarget(
            name: "SessionTests",
            dependencies: [
                "Calendars", "Health", "Reminders", "Session", "WorkoutRules", "WorkoutStore",
            ],
            swiftSettings: mainActorByDefault,
        ),
        .testTarget(
            name: "DesignSystemTests",
            dependencies: [
                "DesignSystem",
                .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
            ],
            // Reference images ship inside the test bundle: Xcode Cloud runs tests on a machine
            // that has the built products but not the source checkout.
            resources: [.copy("__Snapshots__")],
            swiftSettings: mainActorByDefault,
        ),
    ],
)
