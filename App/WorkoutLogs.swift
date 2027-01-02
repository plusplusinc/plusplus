import DesignSystem
import Foundation
import Session
import WorkoutStore

extension WorkoutMenu.Log {
    init(_ workoutSession: WorkoutSession, locale: Locale) {
        self.init(
            id: workoutSession.id,
            day: workoutSession.dayText(locale: locale),
            length: workoutSession.minutesText(locale: locale),
        )
    }
}
