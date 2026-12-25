// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import Foundation
import SwiftUI
import Testing
@testable import DesignSystem

/// The ++ drawer open over a workout, and the Workouts screen's list, built from the components
/// the app composes them from. The drawer's menu and the Workouts screen live in the app, which
/// has no test target; their bars, and the drawer's motion, are checked on the simulator.
@Suite("Drawer")
struct DrawerSnapshotTests {
    private static let screenWidth: CGFloat = 390
    /// An iPhone's height, so the drawer and the screen beside it are drawn whole.
    private static let screenHeight: CGFloat = 844

    /// The place the drawer marks. An open workout marks Workouts, so it draws as `.workouts`.
    private enum Showing: Equatable {
        case workouts
        case routine
        case log
    }

    /// The drawer as `DrawerMenu` lays it out: the title, then Workouts, Routine, and Log, one
    /// marked.
    private func menu(showing: Showing) -> some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            Text(verbatim: "PlusPlus")
                .ppFixedTitleFont()
                .foregroundStyle(.pp(.textPrimary))
                .padding(.horizontal, Spacing.sm)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Button("Workouts", systemImage: "checklist") { }
                    .buttonStyle(.drawer(isSelected: showing == .workouts))
                Button("Routine", systemImage: "calendar") { }
                    .buttonStyle(.drawer(isSelected: showing == .routine))
                Button("Log", systemImage: "book.closed") { }
                    .buttonStyle(.drawer(isSelected: showing == .log))
            }
            .drawerMarks()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Spacing.sm)
        .padding(.top, Spacing.sm)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private struct Row: Identifiable {
        let id = UUID()
        let name: String
    }

    private static let rows = [Row(name: "Goblet squat"), Row(name: "Romanian deadlift")]

    /// A workout screen behind, slid aside to its sliver.
    private var workout: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            EditableTitle(
                text: .constant("Leg day"),
                edit: .constant(TitleEdit()),
                placeholder: "New workout",
                accessibilityLabel: "Workout name",
                accessibilityHint: "Renames the workout.",
            )
            Rail(Self.rows) { row in
                RowLabel(title: row.name, detail: ["3 × 10 reps", "35 lb"])
                    .railRow()
            } end: {
                FloatingButtonRoom()
            }
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.pp(.background))
    }

    private func drawer(showing: Showing) -> some View {
        SideDrawer(isOpen: .constant(true), progress: 1) {
            menu(showing: showing)
        } content: {
            workout
        }
        .frame(height: Self.screenHeight)
    }

    @Test("The drawer open on a workout: Workouts is marked, Routine and Log under it")
    func workoutsShowing() {
        assertThemedSnapshots(of: drawer(showing: .workouts), width: Self.screenWidth)
    }

    @Test("The drawer open on Routine: Routine is marked, between Workouts and Log")
    func routineShowing() {
        assertThemedSnapshots(
            of: drawer(showing: .routine),
            width: Self.screenWidth,
            atLargestSize: false,
        )
    }

    @Test("The drawer open on Log: Log is marked, its mark's left edge where Workouts' is")
    func logShowing() {
        assertThemedSnapshots(of: drawer(showing: .log), width: Self.screenWidth)
    }

    /// In Void the dimmed sliver was as black as the drawer; it stands on its own lifted
    /// ground, the dimmed rows on it. Colors only: the layout at AX5 is `workoutsShowing`'s.
    @Test("In Void the sliver stands lifted off the black drawer")
    func voidShowing() {
        assertThemedSnapshots(
            of: drawer(showing: .workouts).environment(\.isVoid, true),
            width: Self.screenWidth,
            atLargestSize: false,
        )
    }

    /// The Workouts screen's content as `WorkoutsScreen` lays it out, under its bar.
    private func workoutsList(_ names: [String]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Workouts")
                .ppFixedTitleFont()
                .foregroundStyle(.pp(.textPrimary))
                .padding(.horizontal, Spacing.md)
                .padding(.bottom, Spacing.md)
            ForEach(names, id: \.self) { name in
                WorkoutRow(name)
                    .padding(.horizontal, Spacing.md)
                    .overlay(alignment: .bottom) { RowLine().padding(.horizontal, Spacing.md) }
            }
        }
        .padding(.top, Spacing.sm)
        .padding(.bottom, Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.pp(.background))
    }

    /// A filtered Workouts list as `WorkoutsScreen` lays it out: its matches, then Create workout
    /// in its list row's room, naming the filters it carries.
    private func filteredList(_ names: [String], carrying detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(names, id: \.self) { name in
                WorkoutRow(name)
                    .padding(.horizontal, Spacing.md)
                    .overlay(alignment: .bottom) { RowLine().padding(.horizontal, Spacing.md) }
            }
            CreateLabel(title: "Create workout", detail: detail).listRowRoom()
        }
        .padding(.vertical, Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.pp(.background))
    }

    @Test("A filtered Workouts list ends its matches with Create workout, naming the filters")
    func createWorkoutRow() {
        assertThemedSnapshots(
            of: filteredList(["Leg day", "Legs and back"], carrying: "Legs, Dumbbells"),
            width: Self.screenWidth,
        )
    }

    @Test("The Workouts screen: a name per row under a line, a long one wrapping")
    func workoutsScreen() {
        assertThemedSnapshots(
            of: workoutsList([
                "Leg day",
                "Upper body strength, conditioning, and mobility",
                "Chest and back",
                "Core",
            ]),
            width: Self.screenWidth,
        )
    }
}

#endif
