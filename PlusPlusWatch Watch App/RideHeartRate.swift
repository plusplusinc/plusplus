import DesignSystem
import SwiftUI
import WorkoutStore

extension LiveWorkout {
    /// The heart rate against the current set's target, for the set page while a ride's set runs;
    /// nil on any other set, and through a rest or "Start in". The phone sends a target as its
    /// beats a minute, so no zones are needed to read it.
    func heartRateHold(_ readings: [HeartRate], at now: Date, locale: Locale) -> HeartRateHold? {
        guard case .doing = situation(at: now),
              let range = heartRateRange(in: []),
              let standing = heartRateStanding(readings, in: [], at: now)
        else { return nil }
        var reading: HeartRateHold.Reading?
        if case let .reading(beats, place) = standing {
            let place: HeartRateHold.Place = switch place {
            case .notReached: .notReached
            case .inRange: .inRange
            case .tooLow: .tooLow
            case .tooHigh: .tooHigh
            }
            reading = .init(beats: beats, text: beats.localized(locale), place: place)
        }
        return HeartRateHold(
            low: range.low,
            high: range.high,
            target: range.text(locale: locale),
            spokenTarget: range.spoken(locale: locale),
            reading: reading,
            isPaused: workoutSession.isPaused,
        )
    }
}

/// The set page's middle with the ride's `HeartRateBar` under it, where both fit with the count
/// at its full height; else the middle alone, as on the 40 mm SE. `RideBarShown` says which, so
/// the caption keeps the heart rate where the bar is left off.
struct MiddleOverBar<Middle: View>: View {
    let hold: HeartRateHold?
    @ViewBuilder let middle: Middle

    /// Between the count's ink and the slot.
    private static var gap: CGFloat {
        10
    }

    var body: some View {
        if let hold {
            // Fitted high only: the count shrinks to the page's width in either.
            ViewThatFits(in: .vertical) {
                VStack(alignment: .leading, spacing: Self.gap) {
                    middle
                    HeartRateBar(hold, measures: .watch, showsTarget: false)
                        .stillWristDown()
                }
                .preference(key: RideBarShown.self, value: true)
                middle
            }
        } else {
            middle
        }
    }
}

/// Whether the ride's bar shows under the middle.
struct RideBarShown: PreferenceKey {
    static let defaultValue = false

    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

/// The target on the caption line while the bar shows, "target" gray and its numbers in the
/// primary color, as on the phone.
enum RideTargetText {
    static func whole(_ hold: HeartRateHold) -> Text {
        let word = Text("target").foregroundStyle(Color.pp(.textSecondary))
        return Text("\(word) \(numbers(hold))")
    }

    static func numbers(_ hold: HeartRateHold) -> Text {
        Text(verbatim: hold.target).foregroundStyle(Color.pp(.textPrimary))
    }
}
