import SwiftUI

/// The rows of a finished workout's list, or of the workout it turns into: what a `Rail` draws.
public struct FinishedRows<Item: Identifiable> {
    let items: [Item]
    let links: Set<Item.ID>
    let doneOnce: Set<Item.ID>
    let done: Set<Item.ID>
    let cards: [RailCard<Item.ID>]

    /// Every item done, but for a `done` of its own. With sections, `cards` has a card for each.
    public init(
        _ items: [Item],
        links: Set<Item.ID>,
        doneOnce: Set<Item.ID> = [],
        done: Set<Item.ID>? = nil,
        cards: [RailCard<Item.ID>] = [],
    ) {
        self.items = items
        self.links = links
        self.doneOnce = doneOnce
        self.done = done ?? Set(items.map(\.id))
        self.cards = cards
    }
}

/// A finished workout, as the workout screen shows it: its exercises in the same list on the same
/// rail, under its title.
///
/// It and the workout turn into each other in one motion, a row in both staying itself: the rows
/// only one has fade, and the rest close up or make room. It turns into the workout as `isLeaving`
/// turns on, and comes back from it
/// where it `comesBack`; the screen showing it swaps it for the workout once it has turned.
public struct FinishedList<
    Item: Identifiable, Title: View, Row: View, Head: View, Empty: View,
>: View {
    private let done: FinishedRows<Item>
    private let plan: FinishedRows<Item>?
    private let isLeaving: Bool
    private let toTop: Int
    private let scroll: PageScroll?
    private let cardViews: (Bool) -> RailCardViews<Head, Empty>
    private let title: (Bool) -> Title
    private let row: (Item, Bool) -> Row

    @State private var hasArrived: Bool
    /// How far up its content is drawn from where it lies: the way the page or the workout it
    /// takes over from was scrolled, run down to 0 as it turns.
    @State private var lift: CGFloat
    @State private var position = ScrollPosition()
    @State private var scrolledBy = PageScroll()

    /// Not coming back, as from Log and with Reduce Motion, it is in its place
    /// from the first. `plan` is the workout's rows, with none the same as `done`. `scrolled` is
    /// how far what it takes over from was scrolled; how far it is, it keeps in `scroll`. A new
    /// `toTop` scrolls it to its title. `title`, `row`, and `cardViews` are told whether they
    /// show the finished workout, not the workout itself.
    public init(
        _ done: FinishedRows<Item>,
        plan: FinishedRows<Item>? = nil,
        comesBack: Bool = false,
        isLeaving: Bool = false,
        scrolled: CGFloat = 0,
        scroll: PageScroll? = nil,
        toTop: Int = 0,
        cardViews: @escaping (Bool) -> RailCardViews<Head, Empty> = { _ in .none },
        @ViewBuilder title: @escaping (Bool) -> Title,
        @ViewBuilder row: @escaping (Item, Bool) -> Row,
    ) {
        self.done = done
        self.plan = plan
        self.isLeaving = isLeaving
        self.scroll = scroll
        self.toTop = toTop
        self.cardViews = cardViews
        self.title = title
        self.row = row
        _hasArrived = State(initialValue: !comesBack)
        _lift = State(initialValue: scrolled)
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                title(hasArrived)
                    // Over the rows, which cross it as the page turns: under them, a
                    // quick tap on the day opened the exercise passing it.
                    .zIndex(1)
                rail(hasArrived ? done : plan ?? done)
                    .padding(.horizontal, Spacing.md)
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
            cards: rows.cards,
            cardViews: cardViews(hasArrived),
        ) { item in
            row(item, hasArrived).railRow()
        } end: {
            VStack(spacing: 0) {
                // The workout's own, for the page to turn into.
                if !hasArrived, !rows.cards.isEmpty {
                    AddSectionButton { }
                        .padding(.top, Spacing.sm + Spacing.xxs)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
                Color.clear.frame(height: Spacing.md)
            }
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
    /// A section's name coming in where the exercise under it was, once that has cleared it.
    static let nameArrival = Animation.easeOut(duration: nameFade).delay(nameWait)
    private static let nameFade = duration * 0.35
    private static let nameWait = duration * 0.55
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

private struct PreviewExercise: Identifiable {
    let id: String
    var planned: String?
    var done: String?
}

#Preview("Tap to turn it into the workout, and back") {
    @Previewable @State var isLeaving = false
    let bench = PreviewExercise(
        id: "Barbell bench press",
        planned: SpacedParts.text(["3 × 5 reps", "60 lb"], stacked: false),
        done: SpacedParts.text(["3 × 5 reps", "55 lb"], stacked: false),
    )
    let pullUp = PreviewExercise(id: "Pull-up", done: "6, 5, 4 reps")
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
                spoken: "",
            ),
            isDone: isDone,
        ) { }
    }
    .background(Color.pp(.background))
}
