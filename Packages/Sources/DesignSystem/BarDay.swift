#if os(iOS)
import SwiftUI

/// A workout's day in the bar, a button opening the system's menu (`WorkoutMenu`), in one pill of
/// the bar's glass with ••• after it: when the workout comes up next or the
/// day a finished one was and, on a second line, smaller and quieter, the day's clock time, if it
/// has one. How long it takes, or took, heads the menu instead (Dave, 2026-12-31). Where the two
/// lines don't fit the room the bar's buttons leave, the second goes, then the words are smaller.
/// New words roll in inside the button, which resizes to them on the same beat: what shows that Add
/// to routine
/// took, and what turns a finished one's day into its workout's. With Reduce Motion they
/// crossfade. With no `menu`, its workout deleted, it is the words alone, no button, and its second
/// line is how long it took, there being no menu for it to head.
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
    private let detail: String?
    private let spoken: String
    private let menu: WorkoutMenu?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `spoken` is all VoiceOver reads: it takes "40m", in `detail`, for forty meters.
    public init(
        _ face: Face,
        detail: String? = nil,
        spoken: String,
        menu: WorkoutMenu?,
    ) {
        self.face = face
        self.detail = detail
        self.spoken = spoken
        self.menu = menu
    }

    public var body: some View {
        if let menu {
            Menu {
                menu
            } label: {
                fitted
            }
            .menuStyle(.button)
            .buttonStyle(BarItemStyle())
            // A menu reads as a pop-up button, which says it opens one.
            .accessibilityLabel(spoken)
        } else {
            fitted
                .padding(.horizontal, Spacing.md)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
        }
    }

    private var fitted: some View {
        ViewThatFits(in: .horizontal) {
            lines(detail)
            lines(nil)
            lines(nil).dynamicTypeSize(...DynamicTypeSize.large)
        }
        // The largest at which both lines fit the bar's height, which doesn't grow.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func lines(_ detail: String?) -> some View {
        // Closer than their lines stand, as the workout's time and its "Paused" are.
        WholeWidth {
            VStack(spacing: -Spacing.xxs) {
                ZStack {
                    Text(face.words)
                        .font(.ppRowDetail)
                        .fontWeight(.semibold)
                        .foregroundStyle(.pp(face.ink))
                        .rollsWords(on: face, reduceMotion: reduceMotion)
                }
                if let detail {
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
}

/// Asks for whole points of width. The menu's button is given its label's width to the pixel, and
/// one a hair narrower than the words measured left `ViewThatFits` with the lines that drop the
/// clock time, in a button with room for it.
private struct WholeWidth: Layout {
    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) -> CGSize {
        let size = subviews.first?.sizeThatFits(proposal) ?? .zero
        return CGSize(width: size.width.rounded(.up), height: size.height)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        subviews.first?.place(
            at: CGPoint(x: bounds.midX, y: bounds.midY),
            anchor: .center,
            proposal: proposal,
        )
    }
}

#Preview {
    VStack(alignment: .trailing) {
        ForEach([402.0, 190, 150], id: \.self) { width in
            BarDay(
                .init(.coming("Wednesday, Dec 16")),
                detail: "6 PM",
                spoken: "",
                menu: WorkoutMenu(next: .notScheduled),
            )
            .frame(width: width, alignment: .trailing)
        }
        BarDay(
            .init(done: "Thu, Dec 24"),
            spoken: "",
            menu: WorkoutMenu(next: .notScheduled),
        )
        BarDay(.init(done: "Thu, Dec 24"), detail: "42m", spoken: "", menu: nil)
    }
    .background(Color.pp(.background))
}
#endif
