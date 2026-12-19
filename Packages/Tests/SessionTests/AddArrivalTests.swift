import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

extension AppSession {
    /// A Create's arrival of `row`, walked through its steps to the hold for its sheet.
    func heldCreate(of row: WorkoutExercise.ID, wasIdle: Bool = true) -> AddArrival {
        let arrival = beginAdd(of: row, created: .init(wasIdle: wasIdle, needsName: true))
        for step in AddArrival.Step.allCases {
            arrive(arrival, at: step)
        }
        return arrival
    }
}

/// An added exercise's steps onto the workout screen and the hold's end after a Create, which
/// opens the row's sheet only if nothing under way keeps it down. The four taps #226's checks
/// found landing inside the hold each have a test here, a pop during it in
/// `AppSessionScreenTests.poppedWaitSetsNothing`; each fails with its guard gone.
@Suite("Add arrival")
struct AddArrivalTests {
    /// A session on a workout of one bench press row, and the row.
    private func sessionWithRow() throws -> (AppSession, row: WorkoutExercise.ID) {
        let exercise = try #require(Exercise.builtIn(id: "barbell-bench-press"))
        let row = WorkoutExercise(exercise: exercise, weightUnit: .pounds)
        let session = AppSession(
            workout: Workout(name: "Upper", exercises: [row]),
            store: nil,
            namer: .muscleGroupsOnly,
        )
        return (session, row.id)
    }

    /// Every step and tap, as the table holds them: a change to any entry fails here, and the
    /// tests below fail where the app reads it.
    @Test("The table, every step and tap")
    func table() {
        let expected: [AddArrival.Tap: [AddArrival.Step: AddArrival.Response]] = [
            .start: [
                .pickerGoing: .entersWhereItIs, .reachingEnd: .entersWhereItIs,
                .resting: .carriesOn, .entering: .carriesOn, .held: .keepsSheetDown,
            ],
            .add: [
                .pickerGoing: .entersWithLaterAdd, .reachingEnd: .entersWithLaterAdd,
                .resting: .entersWithLaterAdd, .entering: .carriesOn, .held: .keepsSheetDown,
            ],
        ]
        for tap in AddArrival.Tap.allCases {
            for step in AddArrival.Step.allCases {
                let row = expected[tap] ?? [:]
                let want = row[step] ?? (step == .held ? .keepsSheetDown : .carriesOn)
                #expect(AddArrival.response(to: tap, in: step) == want, "\(tap) at \(step)")
            }
        }
    }

    @Test("Start's room keeps the row where the list is before the scroll, and only then")
    func startBeforeTheScroll() {
        for step in AddArrival.Step.allCases {
            let expected = AddArrival.response(to: .start, in: step) == .entersWhereItIs
            #expect(AddArrival.entersWhereItIs(at: step, isMakingRoom: true) == expected, "\(step)")
            #expect(!AddArrival.entersWhereItIs(at: step, isMakingRoom: false), "\(step)")
        }
    }

    @Test("A later add takes over an add before its entry, and one entering carries on")
    func laterAddAtEachStep() throws {
        let (session, row) = try sessionWithRow()
        let takenOver: [AddArrival.Step] = [.pickerGoing, .reachingEnd, .resting]
        for step in AddArrival.Step.allCases where step != .held {
            let first = session.beginAdd(of: row, created: nil)
            session.arrive(first, at: step)
            let later = session.beginAdd(of: row, created: nil)
            #expect(session.isArriving(first) == !takenOver.contains(step), "\(step)")
            #expect(session.isArriving(later))
            session.endArrival(first)
            session.endArrival(later)
        }
    }

    @Test("A later add takes over the steps: the first no longer moves on or ends it")
    func laterAddTakesOver() throws {
        let (session, row) = try sessionWithRow()
        let first = session.beginAdd(of: row, created: nil)
        let later = session.beginAdd(of: row, created: nil)
        #expect(!session.isArriving(first))
        session.arrive(first, at: .entering)
        session.endArrival(first)
        #expect(session.arrivals.map(\.id) == [later.id])
        #expect(session.arrivals.first?.step == .pickerGoing)
    }

    @Test("A created row held for its sheet has come in: a later add doesn't take it over")
    func heldHasComeIn() throws {
        let (session, row) = try sessionWithRow()
        let held = session.heldCreate(of: row)
        #expect(!session.isArriving(held))
        #expect(session.arrivals.isEmpty)
    }

    @Test("The created row's sheet rises at the hold's end, on Customize, its name to type over")
    func sheetRises() async throws {
        let (session, row) = try sessionWithRow()
        await session.openCreatedSheet(session.heldCreate(of: row), after: .zero) { true }
        #expect(session.rowSheet?.id == row)
        #expect(session.rowSheet?.opensCustomizing == true)
        #expect(session.rowSheet?.namesIt == true)
        #expect(session.arrivals.isEmpty)
    }

    @Test("++ tapped late in the hold keeps the sheet down, and the drawer stays open")
    func drawerLateInHold() async throws {
        let (session, row) = try sessionWithRow()
        await session.openCreatedSheet(session.heldCreate(of: row), after: .zero) {
            session.openDrawer()
            return true
        }
        #expect(session.rowSheet == nil, "Both open: the sheet rose over the drawer")
        #expect(session.isDrawerOpen)
    }

    @Test("An edge swipe under way through the hold keeps the sheet down, then and after")
    func edgeSwipeInHold() async throws {
        let (session, row) = try sessionWithRow()
        session.holdDrawer(true)
        await session.openCreatedSheet(session.heldCreate(of: row), after: .zero) { true }
        #expect(session.rowSheet == nil, "The drawer was left drawn open under the sheet")
        session.holdDrawer(false)
        session.openDrawer()
        #expect(session.isDrawerOpen, "The swipe's open was refused")
    }

    @Test("Start pressed in the hold after an idle Create keeps the sheet down")
    func startInHold() async throws {
        let (session, row) = try sessionWithRow()
        await session.openCreatedSheet(session.heldCreate(of: row), after: .zero) { false }
        #expect(session.rowSheet == nil, "The sheet rose over the first exercise growing")
    }

    @Test("A Create during a workout still opens its sheet")
    func createInWorkout() async throws {
        let (session, row) = try sessionWithRow()
        let arrival = session.heldCreate(of: row, wasIdle: false)
        await session.openCreatedSheet(arrival, after: .zero) { false }
        #expect(session.rowSheet?.id == row)
    }

    @Test("A later add still on its way in keeps the sheet down; one landed by then doesn't")
    func laterAddInHold() async throws {
        let (session, row) = try sessionWithRow()
        let first = session.heldCreate(of: row)
        let later = session.beginAdd(of: row, created: nil)
        session.arrive(later, at: .entering)
        await session.openCreatedSheet(first, after: .zero) { true }
        #expect(session.rowSheet == nil, "Rose with a later row still going in")
        session.endArrival(later)

        let second = session.heldCreate(of: row)
        let landed = session.beginAdd(of: row, created: nil)
        session.endArrival(landed)
        await session.openCreatedSheet(second, after: .zero) { true }
        #expect(session.rowSheet?.id == row, "A later pick that had landed kept it down")
    }

    @Test("Add exercise's sheet, or another row's, up at the hold's end keeps it down")
    func sheetsInHold() async throws {
        let (session, row) = try sessionWithRow()
        session.openAddExercise()
        await session.openCreatedSheet(session.heldCreate(of: row), after: .zero) { true }
        #expect(session.rowSheet == nil, "Rose over Add exercise")
        session.closeAddExercise()

        session.openRowSheet(RowSheet(id: row, editsNote: true))
        await session.openCreatedSheet(session.heldCreate(of: row), after: .zero) { true }
        #expect(session.rowSheet?.editsNote == true, "Took the place of the row's sheet open")
    }
}
