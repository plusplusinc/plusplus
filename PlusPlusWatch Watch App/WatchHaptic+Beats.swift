import DesignSystem
import Session
import WatchKit

/// What each `WatchHaptic` plays, all in `beats`, for the maintainer to tune on the wrist. The
/// Watch gives an app no strength to set: a stronger haptic is another type, or another beat.
extension WatchHaptic {
    /// One of the Watch's haptics, `after` seconds from the first.
    private struct Beat {
        let type: WKHapticType
        var after = 0.0
    }

    /// In order. A finish plays one on each of its burst's two beats (`FinishBurst`), as the
    /// phone's two impacts do.
    private var beats: [Beat] {
        switch self {
        case .setLogged: [Beat(type: .success)]
        case .restEnded: [Beat(type: .notification), Beat(type: .notification, after: 0.5)]
        case .startInEnded: [Beat(type: .start)]
        case .setRanOut: [Beat(type: .stop)]
        case .finished: [
                Beat(type: .success),
                Beat(type: .directionUp, after: PrimaryKeyButtonStyle.finishBeat),
            ]
        }
    }

    @MainActor func play() {
        for beat in beats {
            guard beat.after > 0 else {
                WKInterfaceDevice.current().play(beat.type)
                continue
            }
            Task {
                try? await Task.sleep(for: .seconds(beat.after))
                WKInterfaceDevice.current().play(beat.type)
            }
        }
    }
}
