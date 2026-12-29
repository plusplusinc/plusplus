#if os(iOS)
import SwiftUI

/// A workout's day in the bar, a button opening the system's menu (`WorkoutMenu`) in the glass its
/// neighbors have, as tall and as padded (`inBarGlass`): when the workout comes up next or the
/// day a finished one was and, on a second line, smaller and quieter, what goes with it: the
/// day's clock time and how long it takes, or how long it took. Where the two lines don't fit the
/// room the bar's buttons leave, the clock time goes, then the words are smaller. New words roll
/// in inside the button, which resizes to them on the same beat: what shows that Add to routine
/// took, and what turns a finished one's day into its workout's. With Reduce Motion they
/// crossfade. With no `menu`, its workout deleted, it is the words alone, no button.
public struct BarDay: View {
    /// What the first line says, and in what.
    public struct Face: Hashable {
        let words: String
        let ink: ColorToken

        /// When a workout comes up next: "Today" green and "Done today" purple, as a row's line
        /// is; a day and "Not scheduled" white, as its neighbors read, since a row's grays on a
        /// button read as one switched off (2026-12-03).
        public init(_ next: WorkoutRow.Next) {
            words = next.words
            ink = switch next {
            case .up, .doneToday: next.color
            case .coming, .notScheduled: .textPrimary
            }
        }

        /// The day a finished one was, purple as what's done is.
        public init(done day: String) {
            words = day
            ink = .done
        }
    }

    private let face: Face
    private let time: String?
    private let length: String?
    private let spoken: String
    private let menu: WorkoutMenu?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `spoken` is what VoiceOver reads for the day and its time, before the length.
    public init(
        _ face: Face,
        time: String? = nil,
        length: String?,
        spoken: String,
        menu: WorkoutMenu?,
    ) {
        self.face = face
        self.time = time
        self.length = length
        self.spoken = spoken
        self.menu = menu
    }

    public var body: some View {
        let label = [spoken, length].compactMap(\.self).joined(separator: ", ")
        if let menu {
            Menu {
                menu
            } label: {
                fitted
            }
            // As a button, in its neighbors' style: left to the bar, a menu is a control of the
            // bar's own, 36 pt tall, which cut the glass off above and below as the menu closed.
            .menuStyle(.button)
            .buttonStyle(BarMenuStyle())
            // A menu reads as a pop-up button, which says it opens one.
            .accessibilityLabel(label)
        } else {
            fitted
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label)
        }
    }

    private var fitted: some View {
        ViewThatFits(in: .horizontal) {
            lines([time, length])
            lines([length])
            lines([length]).dynamicTypeSize(...DynamicTypeSize.large)
        }
        // The largest at which both lines fit the bar's height, which doesn't grow.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func lines(_ details: [String?]) -> some View {
        // Closer than their lines stand, as the workout's time and its "Paused" are.
        VStack(spacing: -Spacing.xxs) {
            ZStack {
                Text(face.words)
                    .font(.ppRowDetail)
                    .fontWeight(.semibold)
                    .foregroundStyle(.pp(face.ink))
                    .rollsWords(on: face, reduceMotion: reduceMotion)
            }
            if let detail = SpacedParts.text(details.compactMap(\.self), stacked: false) {
                Text(detail)
                    .font(.ppCaption)
                    .foregroundStyle(.pp(.textSecondary))
                    .rollsCharacters(on: detail, reduceMotion: reduceMotion)
            }
        }
        .lineLimit(1)
        .fixedSize()
        // The going words leave inside the button, never over what is around it.
        .clipped()
        .animation(reduceMotion ? .fade : .roll, value: face)
    }
}

#Preview {
    VStack(alignment: .trailing) {
        ForEach([402.0, 190, 150], id: \.self) { width in
            BarDay(
                .init(.coming("Wednesday, Dec 16")),
                time: "6:00 PM",
                length: "1 hr 45 min",
                spoken: "",
                menu: WorkoutMenu(next: .notScheduled),
            )
            .frame(width: width, alignment: .trailing)
        }
        BarDay(
            .init(done: "Thu, Dec 24"),
            length: "42 min",
            spoken: "",
            menu: WorkoutMenu(next: .notScheduled),
        )
        BarDay(.init(done: "Thu, Dec 24"), length: "42 min", spoken: "", menu: nil)
    }
    .background(Color.pp(.background))
}
#endif
