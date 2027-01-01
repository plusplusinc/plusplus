import XCTest

/// A workout's sections with real touches over the scroll view: a row held and dragged across a
/// card's edge, and where a log that leaves a card lands the list. Where a drag can land and
/// which section takes the row are unit-tested in the package (`RailCardTests`,
/// `WorkoutMoveTests`), as is how far the list goes (`ListLandingTests`), and the cards are
/// snapshot-tested (`RailCardSnapshotTests`); this checks that the gesture and the scroll view
/// reach them.
///
/// `nonisolated` because XCTestCase's initializers are; the test drives the UI on the main actor.
final nonisolated class SectionsUITests: XCTestCase {
    private static let first = "Before anyone else is up"
    private static let second = "Heavy"

    @MainActor
    func testSections() {
        let app = XCUIApplication()
        app.launchSeeding(
            ["push-up", "bodyweight-squat", "dumbbell-bench-press", "barbell-row", "biceps-curl"],
            arguments: ["-seedSets", "1", "-seedSections", "2:\(Self.first)|2:\(Self.second)|1:"],
        )
        aRowCrossesAnEdge(in: app)
        aLogLandsTheNextCard(in: app)
    }

    /// The first card's last row, held and let go just under the second card's name, is the
    /// second card's first.
    @MainActor
    private func aRowCrossesAnEdge(in app: XCUIApplication) {
        XCTContext.runActivity(named: "A row dragged across a card's edge joins that card") { _ in
            XCTAssertEqual(
                order(in: app),
                [Self.first, "Push-up", "Bodyweight squat", Self.second, "Dumbbell bench press"],
            )
            let row = app.exerciseRows.element(boundBy: 1)
            let name = app.staticTexts[Self.second]
            row.center.holdAndDrag(to: app.point(x: row.frame.midX, y: name.frame.maxY))
            let crossed = [
                Self.first, "Push-up", Self.second, "Bodyweight squat", "Dumbbell bench press",
            ]
            XCTAssertEqual(reading(order(in: app), becoming: crossed, within: 2), crossed)
            attach(named: "sections-dragged")
        }
    }

    /// The first card's one set logged, the next card's first exercise is current with that
    /// card's name in view above it, under the bar.
    @MainActor
    private func aLogLandsTheNextCard(in app: XCUIApplication) {
        XCTContext.runActivity(named: "A log out of a card lands on the next one's name") { _ in
            app.buttons["Start"].tap()
            app.tapWorkoutKey(reading: "Log set")
            let current = app.exerciseRows.element(boundBy: 1)
            let label = reading(current.label, until: { $0.contains("Set 1 of 1") }, within: 4)
            XCTAssertTrue(
                label.hasPrefix("Bodyweight squat, Set 1 of 1"),
                "The next card's first exercise isn't the current one: \(label)",
            )
            XCTAssertTrue(current.settles(), "The list kept moving")
            let name = app.staticTexts[Self.second].frame
            XCTAssertGreaterThanOrEqual(
                name.minY,
                app.navigationBars.firstMatch.frame.maxY,
                "The next card's name is under the bar",
            )
            XCTAssertLessThanOrEqual(
                name.maxY,
                current.frame.minY,
                "The next card's name isn't above its exercise",
            )
            attach(named: "sections-next-card")
        }
    }

    /// The two named sections' names and the first three exercises', top to bottom, from one
    /// snapshot.
    @MainActor
    private func order(in app: XCUIApplication) -> [String] {
        let names = [Self.first, Self.second]
        return app
            .snapshots {
                $0.identifier == XCUIApplication.exerciseRowID
                    || ($0.elementType == .staticText && names.contains($0.label))
            }
            .sorted { $0.frame.minY < $1.frame.minY }
            .prefix(5)
            .map { String($0.label.prefix { $0 != "," }) }
    }
}
