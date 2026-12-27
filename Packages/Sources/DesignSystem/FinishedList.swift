import SwiftUI

/// A finished workout, as the workout screen shows it: the same list on the same rail, with one
/// exercise open, its heart rate held under the bar, and its title scrolled away over them.
///
/// Scrolling goes from one exercise to the next: as it passes one, the next opens by itself and
/// the last closes as fast, so the list keeps its length and nothing on it jumps. It stops
/// wherever it is let go, and nothing pulls it after. The list moves only as far as it has to
/// (`FinishedPlaces`). A tap on a closed row opens that one, with none of those between.
///
/// Where an open exercise doesn't fit under the chart, as at the accessibility sizes or on a short
/// phone, and with VoiceOver, which goes through every row, it is a plain list: the chart scrolls
/// away with the rest, and a tap alone opens a row.
///
/// Right after Finish it starts from the workout's own rows, the first at `from` below the bar,
/// and comes to its place in one motion, with the title out of sight above it. With VoiceOver the
/// title stays in sight, first to be read.
public struct FinishedList<Item: Identifiable, Title: View, Chart: View, Row: View>: View {
    private let items: [Item]
    private let links: Set<Item.ID>
    private let undone: Set<Item.ID>
    private let hasChart: Bool
    private let from: CGFloat?
    private let moves: Bool
    private let toTop: Int
    private let title: Title
    private let chart: (Item.ID?, @escaping (Item.ID) -> Void) -> Chart
    private let row: (Item, FinishedRowState) -> Row

    @State private var opened: Item.ID?
    @State private var heights: [Item.ID: FinishedRowHeights] = [:]
    @State private var titleHeight: CGFloat = 0
    @State private var chartHeight: CGFloat = 0
    /// The list's room between the bars.
    @State private var visible: CGFloat = 0
    @State private var position = ScrollPosition()
    /// How far it is scrolled, kept out of the view's state: nothing here is drawn from it.
    @State private var scroll = Scrolled()
    /// All the jumps the position has made to rows tapped (`FinishedPlacing`).
    @State private var moved: CGFloat = 0
    @State private var hasArrived: Bool
    /// `hasChart`, once the list has begun to make room for it.
    @State private var showsChart: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// `undone` are the exercises with nothing done, which don't open. `chart` gets the open row
    /// and what opens another. Where it doesn't
    /// `moves`, for Reduce Motion, it is whole from the first, under its title, to be faded in over
    /// the workout under the same one. A new `toTop` scrolls it to its title.
    public init(
        _ items: [Item],
        links: Set<Item.ID>,
        undone: Set<Item.ID>,
        hasChart: Bool,
        from: CGFloat? = nil,
        moves: Bool = true,
        toTop: Int = 0,
        @ViewBuilder title: () -> Title,
        @ViewBuilder chart: @escaping (Item.ID?, @escaping (Item.ID) -> Void) -> Chart,
        @ViewBuilder row: @escaping (Item, FinishedRowState) -> Row,
    ) {
        self.items = items
        self.links = links
        self.undone = undone
        self.hasChart = hasChart
        self.from = moves ? from : nil
        self.moves = moves
        self.toTop = toTop
        self.title = title()
        self.chart = chart
        self.row = row
        let hasArrived = from == nil || !moves
        _hasArrived = State(initialValue: hasArrived)
        _showsChart = State(initialValue: hasArrived && hasChart)
        _opened = State(
            initialValue: hasArrived ? items.first { !undone.contains($0.id) }?.id : nil,
        )
    }

    private var places: FinishedPlaces {
        FinishedPlaces(
            rows: items.map { item in
                let height = heights[item.id] ?? .init()
                return .init(
                    closed: height.closed,
                    open: height.open,
                    opens: !undone.contains(item.id),
                )
            },
            room: visible - (hasChart ? chartHeight : 0) - Spacing.md,
            header: titleHeight,
        )
    }

    private var isMeasured: Bool {
        visible > 0 && titleHeight > 0 && items.allSatisfy { heights[$0.id] != nil }
    }

    /// Whether the list follows the scroll under a chart that stays.
    private func isPinned(_ places: FinishedPlaces) -> Bool {
        !voiceOver && !dynamicTypeSize.isAccessibilitySize && (!isMeasured || places.fits)
    }

    public var body: some View {
        let places = places
        let isPinned = isPinned(places)
        let index = items.firstIndex { $0.id == opened }
        let placing = { (part: FinishedPart) in
            FinishedPlacing(
                part,
                places: places,
                chart: chartHeight,
                hasChart: showsChart,
                isPinned: isPinned,
                opened: index,
                moved: moved,
                arrival: .init(from: from, progress: hasArrived ? 1 : 0),
            )
        }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                title
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { titleHeight = $0 }
                    .modifier(placing(.title))
                    // Over the chart's ground, which reaches up behind it.
                    .zIndex(2)
                // In a stack that is there before it, so one that comes late slides in too.
                VStack(spacing: 0) { chart(opened) { open($0, scrolls: isPinned) } }
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { chartHeight = $0 }
                    .background { FinishedChartGround() }
                    .modifier(placing(.chart))
                    .accessibilityShown(hasChart)
                    .zIndex(1)
                rail
                    .padding(.horizontal, Spacing.md)
                    .modifier(placing(.list))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(
                height: isPinned && isMeasured ? visible + titleHeight + places.length : nil,
                alignment: .top,
            )
        }
        // The chart has a ground of its own under the bar (`pinnedUnderBar(_:)`).
        .scrollEdgeEffectHidden(isPinned && hasChart, for: .top)
        .overlay(alignment: .top) {
            // After a finish the chart comes down from behind the bar, which shows it through.
            if isPinned, hasChart, from != nil {
                Color.clear
                    .frame(height: 0)
                    .background { Color.pp(.background).ignoresSafeArea(edges: .top) }
                    .allowsHitTesting(false)
            }
        }
        .scrollPosition($position)
        // Its own height, not the scroll geometry's, whose container has the bars' insets in it on
        // some passes and not on others.
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { visible = $0 }
        .onScrollGeometryChange(for: CGFloat.self) {
            $0.contentOffset.y + $0.contentInsets.top
        } action: { _, y in
            scroll.y = y
            follow(places, isPinned: isPinned)
        }
        // In a turn of its own, after the workout's list has gone: in that update it would run
        // under
        // that change's animation, or none.
        .task(id: isMeasured) { arrive() }
        .onChange(of: hasChart) {
            guard hasArrived else { return }
            withAnimation(moves ? FinishedMotion.arrival : nil) { showsChart = hasChart }
        }
        .onChange(of: toTop) {
            withAnimation(.snappy) { position.scrollTo(edge: .top) }
        }
    }

    private var rail: some View {
        Rail(
            items,
            links: links,
            opened: opened,
            done: Set(items.map(\.id)).subtracting(undone),
            // Drawn once for all the rows, as they are on each frame of their opening.
            isMoving: true,
        ) { item in
            row(item, FinishedRowState(isOpen: item.id == opened, isDone: hasArrived) {
                open(item.id, scrolls: true)
            })
            .onPreferenceChange(FinishedRowHeights.Key.self) { height in
                if let height, heights[item.id] != height {
                    heights[item.id] = height
                }
            }
            .railRow()
        } end: {
            Color.clear.frame(height: Spacing.md)
        }
    }

    /// Opens the row the scroll has come to. Never from a jump to a row: its place opens none.
    private func follow(_ places: FinishedPlaces, isPinned: Bool) {
        guard isPinned, isMeasured, hasArrived, let opened,
              let index = items.firstIndex(where: { $0.id == opened }),
              let next = places.opened(at: scroll.y, from: index), next != index
        else { return }
        withAnimation(motion) { self.opened = items[next].id }
    }

    /// Opens row `id`, from a tap on it or a finger on the chart. The scroll position jumps to
    /// where that row is come to, and the list moves there from where it was drawn.
    private func open(_ id: Item.ID, scrolls: Bool) {
        guard hasArrived, id != opened, !undone.contains(id),
              let index = items.firstIndex(where: { $0.id == id })
        else { return }
        let places = places
        let target: CGFloat
        if !scrolls {
            target = scroll.y
        } else if isPinned(places) {
            target = places.scrolled(opening: index, from: scroll.y)
        } else {
            // An open row above closes: up by what it gives, so the tapped one stays put.
            var gives: CGFloat = 0
            if let above = items.firstIndex(where: { $0.id == opened }), above < index {
                gives = places.rows[above].open - places.rows[above].closed
            }
            target = max(scroll.y - gives, 0)
        }
        if target != scroll.y {
            position.scrollTo(y: target)
        }
        withAnimation(motion) {
            opened = id
            moved += target - scroll.y
        }
    }

    private var motion: Animation {
        reduceMotion ? .fade : .tapChange
    }

    /// After Finish, once laid out over the workout's rows: scrolled past the title, unseen, then
    /// to its place, the first exercise opening as Start opens it.
    private func arrive() {
        guard isMeasured, !hasArrived else { return }
        if !voiceOver {
            position.scrollTo(y: titleHeight)
        }
        withAnimation(FinishedMotion.arrival) {
            hasArrived = true
            showsChart = hasChart
            opened = items.first { !undone.contains($0.id) }?.id
        }
    }
}

/// How a workout becomes a finished one.
public enum FinishedMotion {
    public static let duration: TimeInterval = 0.62
    static let arrival = Animation.timingCurve(0.3, 0, 0.15, 1, duration: duration)
}

/// What a row of a `FinishedList` is drawn in.
public struct FinishedRowState {
    public let isOpen: Bool
    /// Whether it shows what was done, not yet the plan the workout had.
    public let isDone: Bool
    public let open: () -> Void
}

/// How far a list is scrolled.
private final class Scrolled {
    var y: CGFloat = 0
}

/// The chart's ground, which the rows go under, up behind the bar and the title too, and out in a
/// short fade below it.
private struct FinishedChartGround: View {
    /// More than any bar's height with the status bar's.
    private static let reach: CGFloat = 400

    var body: some View {
        Color.pp(.background)
            .padding(.top, -Self.reach)
            .overlay(alignment: .bottom) {
                LinearGradient(
                    colors: [Color.pp(.background), Color.pp(.background).opacity(0)],
                    startPoint: .top,
                    endPoint: .bottom,
                )
                .frame(height: Spacing.md)
                .offset(y: Spacing.md)
            }
            .allowsHitTesting(false)
    }
}

private struct PreviewExercise: Identifiable {
    let id: String
    let done: String
}

#Preview {
    FinishedList(
        [
            PreviewExercise(id: "Barbell bench press", done: "3 × 5 reps · 55 lb"),
            PreviewExercise(id: "Pull-up", done: "6, 5, 4 reps"),
            PreviewExercise(id: "Dumbbell row", done: "3 × 10 reps per side · 25 lb"),
        ],
        links: ["Barbell bench press"],
        undone: [],
        hasChart: false,
    ) {
        FinishedDay(day: "Thu, Dec 24", length: "42 min", spoken: "")
            .padding(Spacing.md)
    } chart: { _, _ in
    } row: { exercise, state in
        FinishedRow(exercise.id, line: .init(done: exercise.done, spoken: ""), state: state) {
            NextTimeHeading(nil) { }
        }
    }
    .background(Color.pp(.background))
}
