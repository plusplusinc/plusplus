import SwiftUI

/// A finished workout, as the workout screen shows it: its exercises in the same list on the same
/// rail, under its title.
///
/// Right after Finish it starts from the workout's own rows, the first at `from` below the bar, and
/// settles into its place in one motion, as its title comes in over them.
public struct FinishedList<Item: Identifiable, Title: View, Row: View>: View {
    private let items: [Item]
    private let links: Set<Item.ID>
    private let undone: Set<Item.ID>
    private let from: CGFloat?
    private let toTop: Int
    private let title: (Bool) -> Title
    private let row: (Item, Bool) -> Row

    @State private var hasArrived: Bool
    @State private var position = ScrollPosition()

    /// `undone` are the exercises with nothing done. With no `from`, as from Log and with Reduce
    /// Motion, it is in its place from the first. A new `toTop` scrolls it to its title. `title`
    /// and `row` are told whether they show the finished workout, not yet the one it was.
    public init(
        _ items: [Item],
        links: Set<Item.ID>,
        undone: Set<Item.ID>,
        from: CGFloat? = nil,
        toTop: Int = 0,
        @ViewBuilder title: @escaping (Bool) -> Title,
        @ViewBuilder row: @escaping (Item, Bool) -> Row,
    ) {
        self.items = items
        self.links = links
        self.undone = undone
        self.from = from
        self.toTop = toTop
        self.title = title
        self.row = row
        _hasArrived = State(initialValue: from == nil)
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                title(hasArrived)
                rail
                    .padding(.horizontal, Spacing.md)
                    .modifier(FinishedArrival(from: from, progress: hasArrived ? 1 : 0))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollPosition($position)
        // In a turn of its own, after the workout's list has gone: in that update it would run
        // under that change's animation, or none.
        .task {
            guard !hasArrived else { return }
            withAnimation(FinishedMotion.arrival) { hasArrived = true }
        }
        .onChange(of: toTop) {
            withAnimation(.snappy) { position.scrollTo(edge: .top) }
        }
    }

    private var rail: some View {
        Rail(
            items,
            links: links,
            done: Set(items.map(\.id)).subtracting(undone),
            // Drawn once for all the rows, as they are on each frame they change height.
            isMoving: true,
        ) { item in
            row(item, hasArrived).railRow()
        } end: {
            Color.clear.frame(height: Spacing.md)
        }
    }
}

/// How a workout becomes a finished one.
public enum FinishedMotion {
    public static let duration: TimeInterval = 0.62
    static let arrival = Animation.timingCurve(0.3, 0, 0.15, 1, duration: duration)
}

/// Draws a finished workout's list on its way from where the workout's was, `from` below the bar,
/// to where the scroll view has it. Worked out as it scrolls (`visualEffect`), so a finger on it
/// meanwhile moves it.
struct FinishedArrival: ViewModifier, Animatable {
    let from: CGFloat?
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        // Its progress is already on its way, so the effect is not animated again.
        content.animation(nil) { content in
            content.visualEffect { [from, progress] list, proxy in
                let y = proxy.frame(in: .scrollView(axis: .vertical)).minY
                return list.offset(y: Self.lift(from: from, laidOutAt: y, progress: progress))
            }
        }
    }

    /// How far from where it is laid out, `y`, it is drawn.
    nonisolated static func lift(
        from: CGFloat?,
        laidOutAt y: CGFloat,
        progress: CGFloat,
    ) -> CGFloat {
        from.map { ($0 - y) * (1 - progress) } ?? 0
    }
}

private struct PreviewExercise: Identifiable {
    let id: String
    let done: String
    let next: String
}

#Preview {
    FinishedList(
        [
            PreviewExercise(
                id: "Barbell bench press",
                done: "3 × 5 reps · 55 lb",
                next: "3 × 5 reps · 60 lb",
            ),
            PreviewExercise(id: "Pull-up", done: "6, 5, 4 reps", next: "3 × 6 reps"),
        ],
        links: ["Barbell bench press"],
        undone: [],
    ) { _ in
        FinishedDay(day: "Thu, Dec 24", spoken: "")
            .padding(Spacing.md)
    } row: { exercise, isDone in
        FinishedRow(
            exercise.id,
            line: .init(
                done: "Did \(exercise.done)",
                note: .next(exercise.next, isChanged: false),
                spoken: "",
            ),
            isDone: isDone,
        ) { }
    }
    .background(Color.pp(.background))
}
