import SwiftUI

/// A finished workout, as the workout screen shows it: the same list on the same rail, with one
/// exercise open, under its title and its heart rate, which scroll away with the rest.
///
/// It scrolls as any list does, and scrolling changes no row: a tap on a closed one opens it as the
/// open one closes, the tapped row staying under the finger, or with the chart in sight, the chart
/// where it is (`FinishedPlaces`).
///
/// Right after Finish it starts from the workout's own rows, the first at `from` below the bar,
/// and comes to its place in one motion, the chart first under the bar and the title out of sight
/// above it. With VoiceOver the title stays in sight, first to be read.
public struct FinishedList<Item: Identifiable, Title: View, Chart: View, Row: View>: View {
    private let items: [Item]
    private let links: Set<Item.ID>
    private let undone: Set<Item.ID>
    private let hasChart: Bool
    private let from: CGFloat?
    private let isAfterFinish: Bool
    private let moves: Bool
    private let toTop: Int
    private let title: Title
    private let chart: Chart
    private let row: (Item, FinishedRowState) -> Row

    /// The room over the first row with no chart: right after Finish, under the bar as the current
    /// exercise is; opened from Log, the title's.
    private let gap: CGFloat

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
    /// With Reduce Motion, how many times the list has crossfaded, and how far from where it is
    /// scrolled the one going out is drawn.
    @State private var crossfades = 0
    /// The same of what is over the list, where that goes elsewhere too.
    @State private var headerCrossfades = 0
    @State private var lift: CGFloat = 0
    @State private var hasArrived: Bool
    /// Whether it has been scrolled past its title after Finish.
    @State private var isPlaced = false
    /// `hasChart`, once the list has begun to make room for it.
    @State private var showsChart: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    /// `undone` are the exercises with nothing done, which don't open. Where it doesn't `moves`,
    /// for Reduce Motion, it is whole and in its place from the first, to be faded in over the
    /// workout. A new `toTop` scrolls it to its title.
    public init(
        _ items: [Item],
        links: Set<Item.ID>,
        undone: Set<Item.ID>,
        hasChart: Bool,
        from: CGFloat? = nil,
        moves: Bool = true,
        toTop: Int = 0,
        @ViewBuilder title: () -> Title,
        @ViewBuilder chart: () -> Chart,
        @ViewBuilder row: @escaping (Item, FinishedRowState) -> Row,
    ) {
        self.items = items
        self.links = links
        self.undone = undone
        self.hasChart = hasChart
        self.from = moves ? from : nil
        self.moves = moves
        isAfterFinish = from != nil
        gap = from == nil ? 0 : Spacing.lg
        self.toTop = toTop
        self.title = title()
        self.chart = chart()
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
                return .init(closed: height.closed, open: height.open)
            },
            visible: visible,
            header: titleHeight,
            chart: hasChart ? chartHeight : gap,
            // With the rail's own, over its end.
            end: Spacing.md + Spacing.xxs,
        )
    }

    private var isMeasured: Bool {
        visible > 0 && titleHeight > 0 && items.allSatisfy { heights[$0.id] != nil }
    }

    public var body: some View {
        let places = places
        let arrived: CGFloat = hasArrived ? 1 : 0
        let index = items.firstIndex { $0.id == opened }
        let placing = { (part: FinishedPart) in
            FinishedPlacing(
                part,
                header: titleHeight,
                chart: chartHeight,
                gap: gap,
                hasChart: showsChart,
                moved: moved,
                lift: lift,
                arrival: .init(from: from, progress: arrived),
            )
        }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                title
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { titleHeight = $0 }
                    .modifier(placing(.title))
                    .id(headerCrossfades)
                    .transition(.opacity)
                    // Over the chart's ground as that comes in, which reaches up behind it.
                    .zIndex(2)
                // The chart's in a stack that is there before it, so one that comes late slides in
                // too. The rows keep its room by its height as measured, so they move only as
                // `placing` has them.
                ZStack(alignment: .top) {
                    VStack(spacing: 0) { chart }
                        .onGeometryChange(for: CGFloat.self, of: \.size.height) {
                            chartHeight = $0
                        }
                        .background {
                            FinishedChartGround().modifier(UntilArrived(progress: arrived))
                        }
                        .modifier(placing(.chart))
                        .id(headerCrossfades)
                        .transition(.opacity)
                        .accessibilityShown(hasChart)
                        .zIndex(1)
                    rail
                        .padding(.horizontal, Spacing.md)
                        .modifier(placing(.list))
                        .id(crossfades)
                        .transition(.opacity)
                        .animation(nil) { $0.padding(.top, chartHeight) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            // As tall as it will be, at once, as a row opens: what it scrolls to is within it, and
            // is not pulled in as the rows change height.
            .animation(nil) { $0.frame(height: height(places, opened: index), alignment: .top) }
        }
        .overlay(alignment: .top) {
            // After a finish the chart comes down from behind the bar, which shows it through.
            if hasChart, from != nil {
                Color.clear
                    .frame(height: 0)
                    .background { Color.pp(.background).ignoresSafeArea(edges: .top) }
                    .modifier(UntilArrived(progress: arrived))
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
        }
        // In a turn of its own, after the workout's list has gone: in that update it would run
        // under that change's animation, or none.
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
                open(item.id)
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

    /// All of the list, and after Finish at least enough to scroll its title out of sight.
    private func height(_ places: FinishedPlaces, opened: Int?) -> CGFloat? {
        guard isMeasured else { return nil }
        return max(places.height(opening: opened), isAfterFinish ? visible + titleHeight : 0)
    }

    /// Opens row `id`, from a tap on it. The scroll position jumps to where the list goes, and the
    /// list moves there from where it was drawn.
    private func open(_ id: Item.ID) {
        guard hasArrived, id != opened, !undone.contains(id),
              let index = items.firstIndex(where: { $0.id == id })
        else { return }
        let places = places
        let start = scroll.y
        let target = places.scrolled(
            opening: index,
            closing: items.firstIndex { $0.id == opened },
            from: start,
        )
        if target != start {
            position.scrollTo(y: target)
        }
        guard reduceMotion else {
            return withAnimation(.tapChange) {
                opened = id
                moved += target - start
            }
        }
        moved += target - start
        // VoiceOver stays on the row it opened, which a crossfade would replace.
        guard !voiceOver else { return opened = id }
        crossfade(
            to: id,
            lifted: target - start,
            withHeader: target != start && min(start, target) < titleHeight + places.chart,
        )
    }

    /// With Reduce Motion, the changed list fades in over the one going out, as the workout's own
    /// does: that is drawn where it was, `lift` from where the scroll jumped, and goes in a turn of
    /// its own, or it would go without.
    private func crossfade(
        to id: Item.ID,
        lifted lift: CGFloat,
        withHeader: Bool,
    ) {
        self.lift += lift
        Task {
            withAnimation(.fade) {
                opened = id
                crossfades += 1
                headerCrossfades += withHeader ? 1 : 0
                self.lift = 0
            }
        }
    }

    /// After Finish, once laid out over the workout's rows: scrolled past the title, unseen, then
    /// to its place, the first exercise opening as Start opens it.
    private func arrive() {
        guard isMeasured, isAfterFinish, !isPlaced else { return }
        isPlaced = true
        if !voiceOver {
            position.scrollTo(y: titleHeight)
        }
        guard !hasArrived else { return }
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

/// The chart's ground as it comes down over the workout after Finish, up behind the bar too, and
/// out in a short fade below it.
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
        FinishedDay(day: "Thu, Dec 24", spoken: "")
            .padding(Spacing.md)
    } chart: { } row: { exercise, state in
        FinishedRow(exercise.id, line: .init(done: exercise.done, spoken: ""), state: state) {
            NextTimeHeading(nil) { }
        }
    }
    .background(Color.pp(.background))
}
