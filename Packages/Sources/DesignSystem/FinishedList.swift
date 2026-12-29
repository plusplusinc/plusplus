import SwiftUI

/// The rows of a finished workout's list, or of the workout it turns into: what a `Rail` draws.
public struct FinishedRows<Item: Identifiable> {
    let items: [Item]
    let links: Set<Item.ID>
    let doneOnce: Set<Item.ID>
    let done: Set<Item.ID>

    /// Every item done, but for a `done` of its own.
    public init(
        _ items: [Item],
        links: Set<Item.ID>,
        doneOnce: Set<Item.ID> = [],
        done: Set<Item.ID>? = nil,
    ) {
        self.items = items
        self.links = links
        self.doneOnce = doneOnce
        self.done = done ?? Set(items.map(\.id))
    }
}

/// A finished workout, as the workout screen shows it: its exercises in the same list on the same
/// rail, under its title.
///
/// It and the workout turn into each other in one motion, a row in both staying itself: the rows
/// only one has fade, and the rest close up or make room. Right after Finish it starts from the
/// workout's own rows, the first at `from` below the bar, and settles into its place as its title
/// comes in over them. It turns into the workout as `isLeaving` turns on, and comes back from it
/// where it `comesBack`; the screen showing it swaps it for the workout once it has turned.
public struct FinishedList<Item: Identifiable, Title: View, Row: View>: View {
    private let done: FinishedRows<Item>
    private let plan: FinishedRows<Item>?
    private let from: CGFloat?
    private let isLeaving: Bool
    private let toTop: Int
    private let scroll: PageScroll?
    private let title: (Bool) -> Title
    private let row: (Item, Bool) -> Row

    @State private var hasArrived: Bool
    /// How far up its content is drawn from where it lies: the way the page or the workout it
    /// takes over from was scrolled, run down to 0 as it turns.
    @State private var lift: CGFloat
    @State private var position = ScrollPosition()
    @State private var scrolledBy = PageScroll()

    /// With no `from` and not coming back, as from Log and with Reduce Motion, it is in its place
    /// from the first. `plan` is the workout's rows, with none the same as `done`. `scrolled` is
    /// how far what it takes over from was scrolled; how far it is, it keeps in `scroll`. A new
    /// `toTop` scrolls it to its title. `title` and `row` are told whether they show the finished
    /// workout, not the workout itself.
    public init(
        _ done: FinishedRows<Item>,
        plan: FinishedRows<Item>? = nil,
        from: CGFloat? = nil,
        comesBack: Bool = false,
        isLeaving: Bool = false,
        scrolled: CGFloat = 0,
        scroll: PageScroll? = nil,
        toTop: Int = 0,
        @ViewBuilder title: @escaping (Bool) -> Title,
        @ViewBuilder row: @escaping (Item, Bool) -> Row,
    ) {
        self.done = done
        self.plan = plan
        self.from = from
        self.isLeaving = isLeaving
        self.scroll = scroll
        self.toTop = toTop
        self.title = title
        self.row = row
        _hasArrived = State(initialValue: from == nil && !comesBack)
        _lift = State(initialValue: scrolled)
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                title(hasArrived)
                    // Over the rows, which cross it as they settle after Finish: under them, a
                    // quick tap on the next day opened the exercise passing it.
                    .zIndex(1)
                rail(hasArrived ? done : plan ?? done)
                    .padding(.horizontal, Spacing.md)
                    .modifier(FinishedArrival(
                        from: isLeaving ? nil : from,
                        progress: hasArrived ? 1 : 0,
                    ))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(PageLift(lift: lift))
        }
        .scrollPosition($position)
        .headerGround()
        .onScrollGeometryChange(for: CGFloat.self, of: \.scrolledY) { _, y in
            scrolledBy.y = y
            scroll?.y = y
        }
        // In a turn of its own, after the workout's list has gone: in that update it would run
        // under that change's animation, or none. Back in place too, should the workout not open
        // after all.
        .task(id: isLeaving) {
            if isLeaving {
                await leave()
            } else if !hasArrived {
                withAnimation(FinishedMotion.turn) {
                    hasArrived = true
                    lift = 0
                }
            }
        }
        .onChange(of: toTop) {
            withAnimation(.snappy) { position.scrollTo(edge: .top) }
        }
    }

    /// Turns into the workout. The workout's list opens at its top, so this one scrolls there at
    /// once, drawn where it was, and comes down as it turns.
    private func leave() async {
        if scrolledBy.y != 0 {
            withTransaction(\.disablesAnimations, true) {
                lift = scrolledBy.y
                position.scrollTo(edge: .top)
            }
        }
        guard await (try? laterTurn()) != nil else { return }
        withAnimation(FinishedMotion.turn) {
            hasArrived = false
            lift = 0
        }
    }

    private func rail(_ rows: FinishedRows<Item>) -> some View {
        Rail(
            rows.items,
            links: rows.links,
            doneOnce: rows.doneOnce,
            done: rows.done,
            // Drawn once for all the rows, as they are on each frame they change height.
            isMoving: true,
        ) { item in
            row(item, hasArrived).railRow()
        } end: {
            Color.clear.frame(height: Spacing.md)
        }
        .environment(\.isRailTurning, true)
    }
}

/// How far a page is scrolled, for the one that takes over from it. Read in actions, never in
/// `body`, so a scroll draws nothing again.
public final class PageScroll {
    public var y: CGFloat = 0

    public init() { }
}

/// How a workout becomes a finished one, a finished one the workout, and one log another.
public enum FinishedMotion {
    public static let duration: TimeInterval = 0.62
    public static let turn = Animation.timingCurve(0.3, 0, 0.15, 1, duration: duration)
}

/// A row only one of the two lists has, as they turn into each other: gone before the rest reach
/// its place, or in once there is room for it. Its fade is a part of the turn's own way (`Ramp`),
/// since a fade with an animation of its own ran on the turn's all the same.
struct RowTurn: Transition {
    func body(content: Content, phase: TransitionPhase) -> some View {
        content.modifier(Ramp(
            phase.isIdentity ? 1 : 0,
            from: phase == .didDisappear ? 0.8 : 0.6,
            to: 1,
        ))
    }
}

extension EnvironmentValues {
    @Entry var isRailTurning = false
}

/// Draws a page `lift` above where it lies.
private struct PageLift: ViewModifier, Animatable {
    var lift: CGFloat

    var animatableData: CGFloat {
        get { lift }
        set { lift = newValue }
    }

    func body(content: Content) -> some View {
        content.offset(y: -lift)
    }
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
    var planned: String?
    var done: String?
    var since: String?
}

#Preview("Tap to turn it into the workout, and back") {
    @Previewable @State var isLeaving = false
    let bench = PreviewExercise(
        id: "Barbell bench press",
        planned: SpacedParts.text(["3 × 5 reps", "60 lb"], stacked: false),
        done: SpacedParts.text(["3 × 5 reps", "55 lb"], stacked: false),
        since: "up 10 lb from last time",
    )
    let pullUp = PreviewExercise(id: "Pull-up", done: "6, 5, 4 reps", since: "Same as last time")
    let plank = PreviewExercise(id: "Plank", planned: "3 × 45s")
    FinishedList(
        FinishedRows([bench, pullUp], links: []),
        plan: FinishedRows([bench, plank], links: [], done: []),
        isLeaving: isLeaving,
    ) { _ in
        Button("Turn") { isLeaving = true }
            .padding(Spacing.md)
    } row: { exercise, isDone in
        FinishedRow(
            exercise.id,
            line: .init(
                planned: exercise.planned,
                done: exercise.done,
                note: exercise.since.map { AttributedString($0) },
                spoken: "",
            ),
            isDone: isDone,
        ) { }
    }
    .background(Color.pp(.background))
}
