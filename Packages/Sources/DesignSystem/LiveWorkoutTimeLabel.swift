import SwiftUI

/// The label of a workout's time key: the time alone, white, running and paused (decided
/// 2026-11-24). Paused, "Paused" is under it, so it reads as stopped without its color or a
/// tick saying so. The key's button says what a tap does, Pause or Resume, and the time in
/// words.
///
/// `flash` puts a tap's icon in the time's place for a moment, pause as it pauses and play as it
/// runs on: the icon grows in as the time fades, and the time comes back as it now stands. With
/// Reduce Motion the two only fade.
///
/// The label is as wide as the time, whatever else shows: the icon and the word take no room,
/// and the time is SF Mono, so its digits hold still as they tick.
public struct LiveWorkoutTimeLabel: View {
    private let text: String
    private let isPaused: Bool
    private let isOver: Bool
    private let flash: Flash?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Which copy of the time shows, paused or running, as the workout last had it: finished, it
    /// is neither, and keeps the one it ended with.
    @State private var endedPaused = false

    /// What a tap did, shown for a moment by its icon.
    public enum Flash: Sendable {
        case paused
        case resumed

        /// How long the icon stays before it fades: long enough to read, and the time is back
        /// within a second of the tap.
        public static let length: TimeInterval = 0.6

        fileprivate var symbol: String {
            switch self {
            case .paused: "pause.fill"
            case .resumed: "play.fill"
            }
        }
    }

    /// `isOver` once the workout is finished: of one ended while paused, the word goes, and the
    /// time settles to where it stands alone.
    public init(_ text: String, isPaused: Bool, isOver: Bool = false, flash: Flash? = nil) {
        self.text = text
        self.isPaused = isPaused
        self.isOver = isOver
        self.flash = flash
    }

    public var body: some View {
        // A copy running and a copy paused, crossfading: the time sits a little higher with
        // the word under it, and one time moving there would slide on every pause.
        ZStack {
            time
                .id(isOver ? endedPaused : isPaused)
                .transition(.opacity)
        }
        .animation(.fade, value: isPaused)
        .animation(.fade, value: isOver)
        .onChange(of: isPaused, initial: true) {
            if !isOver {
                endedPaused = isPaused
            }
        }
        .opacity(flash == nil ? 1 : 0)
        .overlay {
            // Not a `Label`: in a bar, a label shows its icon alone.
            if let flash {
                Image(systemName: flash.symbol)
                    .font(.ppWorkoutTime)
                    .imageScale(.large)
                    .foregroundStyle(.pp(.textPrimary))
                    .id(flash)
                    .transition(
                        reduceMotion ? .opacity : .scale(scale: 0.5).combined(with: .opacity),
                    )
                    .accessibilityHidden(true)
            }
        }
        .animation(flash == nil ? .fade : .quickChange, value: flash)
        .padding(.horizontal, Spacing.xs)
        .fixedSize()
    }

    /// The time, and while paused the word under it, the two centered where the time alone was.
    private var time: some View {
        // Closer than their lines stand, so the two fit the bar's height at its largest text.
        VStack(spacing: -Spacing.xxs) {
            Text(text)
                .font(.ppWorkoutTime)
                .foregroundStyle(.pp(.textPrimary))
            if isPaused {
                Text("Paused")
                    .font(.ppCaption)
                    // The bar grows its text but not its height, and the time needs the room.
                    .dynamicTypeSize(...DynamicTypeSize.large)
                    .foregroundStyle(.pp(.textSecondary))
                    // No wider than the time: the key holds its width through a pause.
                    .fixedSize()
                    .frame(width: 0)
                    .transition(.opacity)
            }
        }
    }
}

#Preview {
    @Previewable @State var isPaused = false
    @Previewable @State var flash: LiveWorkoutTimeLabel.Flash?
    VStack(spacing: Spacing.md) {
        LiveWorkoutTimeLabel("04:12", isPaused: false)
        LiveWorkoutTimeLabel("04:12", isPaused: true)
        LiveWorkoutTimeLabel("1:04:12", isPaused: false)
        LiveWorkoutTimeLabel("04:12", isPaused: false, flash: .paused)
        Button {
            isPaused.toggle()
            flash = isPaused ? .paused : .resumed
        } label: {
            LiveWorkoutTimeLabel("04:12", isPaused: isPaused, flash: flash)
        }
        .task(id: isPaused) {
            try? await Task.sleep(for: .seconds(LiveWorkoutTimeLabel.Flash.length))
            flash = nil
        }
    }
    .padding()
    .background(Color.pp(.background))
}
