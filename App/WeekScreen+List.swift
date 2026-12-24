import DesignSystem
import SwiftUI
import WorkoutStore

extension WeekScreen {
    /// The Workouts card: `rows` in a scroll view of their own, which the page caps
    /// (`CappedStack`) so Shuffle's card stays on the screen, then "Add workout", fixed at the
    /// card's foot under a line across the card's whole width, there only while a row `hasRows`
    /// above it, outside the scroll. The scroll view spans the card's width,
    /// so a held row's card, wider than its row, is never cut at the sides; it clips only above
    /// and below. It bounces whether or not the rows overflow it, so a short routine shows
    /// its words past an end too, and shades the edge a row runs on
    /// past (`scrollEdgeShades`). Pulled past an end, it shows a few words there, as tall as the
    /// row beside them (`PastEndNote`), a fresh pick each pull (`pullWords`).
    func listCard(hasRows: Bool, @ViewBuilder rows: () -> some View) -> some View {
        Card("Workouts") {
            ScrollView {
                rows()
                    .coordinateSpace(.named(Self.listSpace))
                    .pastEnd(.top, words: pullWords.above, height: rowHeight)
                    .pastEnd(.bottom, words: pullWords.below, height: lastRowHeight)
                    .padding(.horizontal, Spacing.md)
            }
            .scrollBounceBehavior(.always)
            .scrollClipDisabled()
            .mask { Rectangle().padding(.horizontal, -Spacing.xl) }
            .scrollPosition($scrollPosition)
            .onScrollGeometryChange(for: ScrollExtent.self, of: ScrollExtent.init) {
                listExtent = $1
                keepArrivalInView(on: $1, in: \.inList, with: $scrollPosition)
            }
            // A held row scrolls the list while it overflows, else the page (`body`).
            .railAutoscroll($scrollPosition)
            .onScrollGeometryChange(for: PullWords.Pulled.self, of: PullWords.Pulled.init) {
                pullWords.pull($0, to: $1, below: wordsBelow)
            }
            .onScrollPhaseChange { pullWords.isTouched = $1 == .interacting }
            .scrollEdgeShades(topRadius: Radius.card)
            // Outermost, so the shades span the card as the scroll view does.
            .padding(.horizontal, -Spacing.md)
            addRow(hasRows: hasRows)
        }
        .sensoryFeedback(.rowPlaced, trigger: landings)
    }

    /// What shows past the list's top as it is pulled down.
    static let wordsAbove = [
        "the before-times",
        "long, long ago",
        "everything leading up to this moment",
        "day zero",
        "hey, eyes forward",
        "in the books",
        "--",
    ]

    /// What shows past the list's end as it is pulled up; with Shuffle on, one more.
    var wordsBelow: [String] {
        [
            "and so on and so forth",
            "++",
            "onwards and upwards",
            "keep at it",
            "once more into the fray",
            "\u{1F4C8}",
        ] + (session.weekPlan.ordering == .shuffle ? ["I don't know. Let's find out."] : [])
    }

    /// The stack's push: the session's workout pushed onto Week, which the back button and the
    /// back swipe pop.
    var isWorkoutPushed: Binding<Bool> {
        Binding {
            session.screen == .weekWorkout
        } set: { isPushed in
            if !isPushed {
                session.popWorkout()
            }
        }
    }

    func reorder(_ ids: [Workout.ID]) {
        session.reorderWeek(ids)
    }

    /// Moves the workout at `place` in `movable`, the order's workouts, one place with
    /// VoiceOver's Move up or Move down, and says which workout it passed, by the name its row
    /// shows, as the workout screen's rows do. Offered only where that place is in the order.
    func step(_ movable: [Workout], at place: Int, wentUp: Bool) {
        let to = wentUp ? place - 1 : place + 1
        let passed = namer.listedName(of: movable[to])
        var ids = movable.map(\.id)
        ids.insert(ids.remove(at: place), at: to)
        reorder(ids)
        AccessibilityNotification.Announcement(movedPast(passed, wentUp: wentUp)).post()
    }

    var calendar: Calendar {
        .current
    }

    /// The least the Workouts card is capped to: one and a half rows of the list, and "Add
    /// workout".
    var listMinimum: CGFloat {
        rowHeight * 1.5 + addRowHeight
    }

    private func addRow(hasRows: Bool) -> some View {
        Button {
            addDetent = .medium
            isAdding = true
        } label: {
            HStack(alignment: .center, spacing: 0) {
                GripPlace {
                    Image(systemName: "plus")
                        .fontWeight(.semibold)
                        .foregroundStyle(.pp(.accentThin))
                        .accessibilityHidden(true)
                }
                Text("Add workout")
                    .font(.ppWorkoutName)
                    .foregroundStyle(.pp(.textPrimary))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, Spacing.md)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        // Edge to edge across the card, under the rows, whose own lines stay inset; none with
        // no row above it, fading as the first row enters or the last leaves.
        .overlay(alignment: .top) {
            RowLine()
                .padding(.horizontal, -Spacing.md)
                .opacity(hasRows ? 1 : 0)
                .animation(reduceMotion ? .fade : .railChange, value: hasRows)
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { addRowHeight = $0 }
        .accessibilityIdentifier("week.add")
    }
}

/// The words past each end of Routine's list: a new pick, at random and never the last one
/// again, each time a finger's pull past that end starts, there only while the list is pulled
/// past it, so they never draw under the rows as a row enters or the list grows.
struct PullWords {
    private(set) var above: String?
    private(set) var below: String?
    private var lastAbove: String?
    private var lastBelow: String?
    /// Whether a finger is on the list (`ScrollPhase.interacting`).
    var isTouched = false

    /// Whether the list is pulled past its top, and past its end.
    struct Pulled: Equatable {
        let top: Bool
        let bottom: Bool

        init(_ geometry: ScrollGeometry) {
            let extent = ScrollExtent(geometry)
            top = extent.isPulledPastTop
            bottom = extent.isPulledPastEnd
        }
    }

    /// A finger's pull past an end that starts picks its words, the end's, `below` for the list's
    /// end; the list back at that end drops them.
    mutating func pull(_ old: Pulled, to new: Pulled, below words: [String]) {
        var generator = SystemRandomNumberGenerator()
        if new.top, !old.top, isTouched {
            above = PastEndNote.pick(
                among: WeekScreen.wordsAbove,
                after: lastAbove,
                using: &generator,
            )
            lastAbove = above
        }
        if new.bottom, !old.bottom, isTouched {
            below = PastEndNote.pick(among: words, after: lastBelow, using: &generator)
            lastBelow = below
        }
        if !new.top {
            above = nil
        }
        if !new.bottom {
            below = nil
        }
    }
}
