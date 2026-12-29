import DesignSystem
import Foundation
import Session
import WorkoutStore

extension AppSession {
    /// The rows of `workout`'s Logs, but for the one on the page showing.
    func logRows(
        of workout: Workout.ID,
        besides shown: WorkoutSession.ID? = nil,
        locale: Locale,
    ) -> [LogsMenu.Log] {
        logs(of: workout, besides: shown).map {
            LogsMenu.Log(
                id: $0.id,
                day: $0.dayText(locale: locale),
                length: $0.minutesText(locale: locale),
            )
        }
    }
}
