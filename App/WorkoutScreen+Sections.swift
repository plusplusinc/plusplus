import DesignSystem
import SwiftUI
import WorkoutStore

/// The workout's sections as cards on the rail.
extension WorkoutScreen {
    /// One for each section, none for a workout that has none.
    var sectionCards: [RailCard<WorkoutExercise.ID>] {
        workout.sections.map { section in
            RailCard(id: section.id, rows: workout.rows(in: section.id).map(\.id))
        }
    }

    /// What each section's card shows beside its exercises. In a workout there is nothing to name
    /// or to fill, so an unnamed section shows no name and an empty one doesn't show: from Start's
    /// grow, not its press, when they would move the list ahead of it. A card's top is where the
    /// list lands the exercise first in it (`landingSection(of:)`).
    func sectionViews(
        isWorkingOut: Bool,
        tracking: RowTracking,
    ) -> RailCardViews<some View, AddExerciseRow> {
        let names = Dictionary(
            workout.sections.map { ($0.id, $0.name) },
            uniquingKeysWith: { first, _ in first },
        )
        return RailCardViews(hidesEmpty: isWorkingOut) { id in
            SectionHead(name: names[id] ?? "", showsPlaceholder: !isWorkingOut)
                .landingMark(id == tracking.section)
                .reportingFrame(tracking.isOn) {
                    placeCard(of: id, at: $0.minY, placing: tracking.placing)
                }
        } empty: { _ in
            AddExerciseRow()
        }
    }
}
