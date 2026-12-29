import DesignSystem
import Foundation
import Session
import WorkoutStore

extension AppSession {
    /// The rows of `workout`'s Logs, the one on the page showing, `shown`, among them.
    func logRows(
        of workout: Workout.ID,
        showing shown: WorkoutSession.ID? = nil,
        locale: Locale,
    ) -> [WorkoutMenu.Log] {
        logs(of: workout, showing: shown).map {
            WorkoutMenu.Log(
                id: $0.id,
                day: $0.dayText(locale: locale),
                length: $0.minutesText(locale: locale),
            )
        }
    }
}
