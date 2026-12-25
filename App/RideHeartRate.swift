import DesignSystem
import Session
import SwiftUI
import WorkoutStore

extension WorkoutScreen {
    /// The current exercise's heart rate against its target, on a ride that has one: nil, with no
    /// room kept, with none, or where no heart rate can come. It keeps its room through a rest and
    /// "Start in", unseen. `isSpoken`, its own element for VoiceOver, as the row's label is one.
    func rideHeartRate(of id: WorkoutExercise.ID, isSpoken: Bool = false) -> RideHeartRate? {
        guard let shown, shown.currentSet?.row == id, canShowHeartRate,
              let range = shown.heartRateRange(in: session.health.heartRateZones)
        else { return nil }
        let isDoing = if case .doing = drawnStatus { true } else { false }
        return RideHeartRate(
            session: session,
            live: shown,
            range: range,
            isShown: isDoing,
            isSpoken: isSpoken,
        )
    }

    private var canShowHeartRate: Bool {
        #if DEBUG
        if LaunchOptions.heartRate != nil {
            return true
        }
        #endif
        return session.canReadHeartRate
    }
}

/// A ride's `HeartRateBar`, read each second while its set runs, as its rule waits on the clock
/// (`LiveWorkout.heartRateStanding(_:in:at:)`). A view of its own, so a reading draws it again and
/// not the whole workout screen.
struct RideHeartRate: View {
    let session: AppSession
    let live: LiveWorkout
    let range: HeartRateRange
    /// Whether the set runs. Not, it fades as it last stood.
    let isShown: Bool
    let isSpoken: Bool

    @State private var second = Date.now
    @State private var last = KeptHold()
    @Environment(\.locale) private var locale

    var body: some View {
        let bar = HeartRateBar(hold(at: max(second, .now)))
        ZStack {
            if isSpoken {
                // The element alone, where the row's own bar can't be one.
                bar.opacity(0.01).frame(height: 1).clipped().allowsHitTesting(false)
            } else {
                bar.environment(\.heartsBeat, isShown)
            }
        }
        .opacity(isShown ? 1 : 0)
        .animation(.fade, value: isShown)
        .accessibilityShown(isShown && isSpoken)
        .task(id: isShown) {
            while isShown, !Task.isCancelled {
                second = .now
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func hold(at now: Date) -> HeartRateHold {
        if isShown || last.hold == nil {
            last.hold = HeartRateHold(
                range,
                live.heartRateStanding(
                    readings(at: now),
                    in: session.health.heartRateZones,
                    at: now,
                ),
                isPaused: live.workoutSession.isPaused,
                locale: locale,
            )
        }
        return last.hold ?? HeartRateHold(range, nil, isPaused: false, locale: locale)
    }

    private func readings(at now: Date) -> [HeartRate] {
        #if DEBUG
        if let beats = LaunchOptions.heartRate?.beatsPerMinute {
            return HeartRate.steady(beats, until: now)
        }
        #endif
        return session.heartRates
    }
}

/// The bar last drawn, read, not observed, so keeping it redraws nothing.
private final class KeptHold {
    var hold: HeartRateHold?
}

extension HeartRateHold {
    init(
        _ range: HeartRateRange,
        _ standing: HeartRateStanding?,
        isPaused: Bool,
        locale: Locale,
    ) {
        var reading: Reading?
        if case let .reading(beats, place) = standing {
            let place: Place = switch place {
            case .notReached: .notReached
            case .inRange: .inRange
            case .tooLow: .tooLow
            case .tooHigh: .tooHigh
            }
            reading = Reading(beats: beats, text: beats.localized(locale), place: place)
        }
        self.init(
            low: range.low,
            high: range.high,
            target: range.text(locale: locale),
            spokenTarget: range.spoken(locale: locale),
            reading: reading,
            isPaused: isPaused,
        )
    }
}
