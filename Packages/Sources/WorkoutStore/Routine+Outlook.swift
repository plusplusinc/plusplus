import Foundation

extension Routine {
    /// Every subroutine as read at one moment, for what isn't one card's own: when a workout comes
    /// up, whichever has it.
    public struct Outlook: Equatable, Sendable {
        /// A subroutine and how it reads.
        public struct Part: Equatable, Sendable {
            public let subroutine: Subroutine
            public let outlook: Subroutine.Outlook

            public init(_ subroutine: Subroutine, _ outlook: Subroutine.Outlook) {
                self.subroutine = subroutine
                self.outlook = outlook
            }
        }

        private let parts: [Part]
        private let calendar: Calendar

        /// `parts` in the order of their cards.
        public init(_ parts: [Part], calendar: Calendar) {
            self.parts = parts
            self.calendar = calendar
        }

        /// Whether anything is scheduled (`Routine.isSet`).
        public var isSet: Bool {
            parts.contains(where: \.subroutine.isSet)
        }

        /// Whether it can say when a workout comes up: something is scheduled, and the finishes
        /// were read.
        public var saysWhen: Bool {
            parts.contains { $0.subroutine.isSet && $0.outlook.upNext != nil }
        }

        /// The subroutine a Start of `workout` counts for, whose day and time are the workout's: of
        /// those that have it, the one it was started from; else the one that gives it soonest, a
        /// turn today at its time today first; with no days on any, the first. Nil with none.
        public func turn(
            of workout: Workout.ID,
            startedFrom started: Subroutine.ID? = nil,
        ) -> Part? {
            let having = parts.filter { $0.subroutine.order.contains(workout) }
            if let from = having.first(where: { $0.subroutine.id == started }) {
                return from
            }
            let turns = having.map { part in
                let startsAt = part.outlook.days[workout]
                    .map { part.subroutine.start(on: $0, calendar: calendar) }
                return (part: part, startsAt: startsAt ?? .distantFuture)
            }
            return turns.min { $0.startsAt < $1.startsAt }?.part
        }
    }
}
