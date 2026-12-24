import SwiftUI

/// A finished workout's page: a header, its heart rate where there is any, and its exercises,
/// scrolled as one, with the chart and the list telling of each other.
///
/// Scrolled up to the bar, the chart stays there, shrinking to its compact form as the list
/// comes up under it: by the scroll's own place, not on a clock, and in room of its own, so the
/// content is one length throughout. As the list scrolls, the exercise being read
/// (`ReadingLine`) is lit in the chart; back at the top, none is. A finger on the line lights
/// the exercise of the set under it instead and brings its row into view, and that one stays lit
/// once the finger lifts, until the list is scrolled by hand. With the chart not yet at the bar
/// the list waits for the finger to lift, or the line would move out from under it. The lit
/// exercise's row says so too (`heartRateMark(_:)`).
///
/// At the accessibility sizes, and in a window too short for both, the chart scrolls away with
/// the rest, and only a finger lights an exercise. Rows say which they are with
/// `heartRateRow(_:)`; what a tile opens (`ValueTiles`) is shown with `ShowInScroll`.
public struct HeartRateScroll<Header: View, Rows: View>: View {
    private let trace: HeartRateTrace?
    private let header: Header
    private let rows: Rows

    @State private var link = HeartRateLink()
    @State private var position = ScrollPosition()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// The shortest area between the bars that the chart is pinned in.
    private static var leastHeight: CGFloat {
        480
    }

    public init(
        _ trace: HeartRateTrace?,
        @ViewBuilder header: () -> Header,
        @ViewBuilder rows: () -> Rows,
    ) {
        self.trace = trace
        self.header = header()
        self.rows = rows()
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                header
                    .padding(.horizontal, Spacing.md)
                if let trace {
                    chart(trace)
                        // The heart rate can come over from the Watch after the screen has.
                        .transition(.opacity)
                }
                rows
                    .padding(.horizontal, Spacing.md)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(.fade, value: trace == nil)
            .coordinateSpace(.named(HeartRateLink.space))
        }
        .scrollPosition($position)
        .onScrollGeometryChange(for: ScrollExtent.self) { ScrollExtent($0) } action: {
            link.scrolled(to: $1, leastHeight: Self.leastHeight)
        }
        .onScrollPhaseChange { _, phase in
            if phase == .interacting {
                link.scrolledByHand()
            }
        }
        .onChange(of: dynamicTypeSize.isAccessibilitySize, initial: true) {
            link.isLarge = $1
        }
        .onChange(of: trace == nil, initial: true) {
            link.hasChart = !$1
        }
        .environment(link)
        .environment(\.showInScroll, ShowInScroll { show($0) })
    }

    private func chart(_ trace: HeartRateTrace) -> some View {
        PinnedHeartRate(trace: trace, link: link) { mark in
            link.pick(mark)
            if let mark, !link.isTouched || link.isCompact {
                show(mark.exercise)
            }
        } onTouch: { isTouched in
            link.isTouched = isTouched
            if !isTouched, let mark = link.mark {
                show(mark.exercise)
            }
        }
        .zIndex(1)
    }

    private func show(_ id: AnyHashable) {
        guard let y = link.scroll(toShow: id) else { return }
        withAnimation(reduceMotion ? nil : .scroll) {
            position.scrollTo(y: y)
        }
    }
}

/// The chart in the page, held at the bar once the page is scrolled that far.
private struct PinnedHeartRate: View {
    let trace: HeartRateTrace
    let link: HeartRateLink
    let onPick: (HeartRateTrace.Mark?) -> Void
    let onTouch: (Bool) -> Void

    /// How far under the bar the page has gone past the chart's place, no more than matters.
    @State private var past: CGFloat = 0

    private static let height: CGFloat = 112
    /// How much lower it is in its compact form.
    private static let drop = height - HeartRateMetrics.compact
    /// How far on from its compact form rows are under it, for its foot's fade to be whole.
    private static let ramp = Spacing.md

    var body: some View {
        let isPinned = link.isPinned
        let shrink = isPinned ? min(past / Self.drop, 1) : 0
        VStack(spacing: 0) {
            HeartRateChart(
                trace,
                lit: link.lit,
                picked: link.mark,
                height: Self.height,
                shrink: shrink,
                onPick: onPick,
                onTouch: onTouch,
            )
            .padding(.horizontal, Spacing.md)
            .background { ground(shrink) }
            // The room it gave up, so nothing under it moves for that.
            Color.clear.frame(height: Self.drop * shrink)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
            link.pinnedHeight = $0 - Self.drop
        }
        .visualEffect { content, proxy in
            content.offset(y: isPinned ? max(-proxy.frame(in: .scrollView).minY, 0) : 0)
        }
        .onGeometryChange(for: CGFloat.self) { [limit = Self.drop + Self.ramp] proxy in
            min(max(-proxy.frame(in: .scrollView).minY, 0), limit)
        } action: {
            past = $0
            link.isCompact = $0 >= Self.drop
        }
    }

    /// The screen's own color behind it, up past the bar, and its foot fading out over the rows.
    private func ground(_ shrink: CGFloat) -> some View {
        VStack(spacing: 0) {
            Color.pp(.background)
                .padding(.top, -200)
                .opacity(min(shrink * 3, 1))
            LinearGradient(
                colors: [.pp(.background), .pp(.background).opacity(0)],
                startPoint: .top,
                endPoint: .bottom,
            )
            .frame(height: Spacing.md)
            .padding(.bottom, -Spacing.md)
            .opacity(link.isPinned ? max(past - Self.drop, 0) / Self.ramp : 0)
        }
        .allowsHitTesting(false)
    }
}

/// What ties a page's list to its chart: where its rows are, and which exercise is lit.
@Observable
final class HeartRateLink {
    /// What is where: a row, or one of the parts that show as one.
    struct Place: Hashable {
        let id: AnyHashable
        var part = 0
    }

    nonisolated static let space = "page"

    /// The exercise lit: the one a finger picked, else the one being read.
    private(set) var lit: String?
    /// The set a finger picked, until the list is scrolled by hand.
    private(set) var mark: HeartRateTrace.Mark?
    /// Whether the chart stays at the bar.
    private(set) var isPinned = true

    @ObservationIgnored var isLarge = false {
        didSet { follow() }
    }

    /// With no chart, nothing is lit.
    @ObservationIgnored var hasChart = false {
        didSet { follow() }
    }

    /// Whether a finger is picking along the line.
    @ObservationIgnored var isTouched = false
    /// Whether the chart is at the bar in its compact form, where scrolling leaves it be.
    @ObservationIgnored var isCompact = false
    /// The chart's height in its compact form.
    @ObservationIgnored var pinnedHeight: CGFloat = 0
    @ObservationIgnored private var read: String?
    @ObservationIgnored private var places: [Place: ClosedRange<CGFloat>] = [:]
    @ObservationIgnored private var exercises: Set<String> = []
    @ObservationIgnored private var scroll = ReadingLine.Scroll(y: 0, endY: 0, height: 0)
    @ObservationIgnored private var leastHeight: CGFloat = 0

    func scrolled(to extent: ScrollExtent, leastHeight: CGFloat) {
        scroll = .init(y: extent.scrolledY, endY: extent.endY, height: extent.containerHeight)
        self.leastHeight = leastHeight
        follow()
    }

    /// A finger scrolling the list takes over from what one picked in the chart.
    func scrolledByHand() {
        guard !isTouched else { return }
        pick(nil)
    }

    /// Picks a set, or none.
    func pick(_ mark: HeartRateTrace.Mark?) {
        guard self.mark != mark else { return }
        self.mark = mark
        follow()
    }

    func put(_ place: Place, isExercise: Bool, at frame: ClosedRange<CGFloat>) {
        places[place] = frame
        if isExercise, let id = place.id.base as? String {
            exercises.insert(id)
        }
        follow()
    }

    func remove(_ place: Place) {
        places[place] = nil
        if let id = place.id.base as? String {
            exercises.remove(id)
        }
    }

    /// Where to scroll to show the row or the part of one known as `id`, clear of the chart as it
    /// is once pinned; nil where it shows.
    func scroll(toShow id: AnyHashable) -> CGFloat? {
        let parts = places.filter { $0.key.id == id && $0.value.lowerBound < $0.value.upperBound }
            .values
        guard let top = parts.map(\.lowerBound).min(), let foot = parts.map(\.upperBound).max()
        else { return nil }
        return ReadingLine.scroll(
            toShow: top ... foot,
            from: scroll,
            // And clear of the fade at its foot.
            covered: isPinned ? pinnedHeight + Spacing.md : 0,
        )
    }

    private func follow() {
        let pins = !isLarge && scroll.height >= leastHeight
        if isPinned != pins {
            isPinned = pins
        }
        let rows = exercises.compactMap { id in places[Place(id: id)].map { (id: id, place: $0) } }
            .sorted { $0.place.lowerBound < $1.place.lowerBound }
        read = pins && hasChart ? ReadingLine.row(in: rows, at: scroll, current: read) : nil
        let now = mark?.exercise ?? read
        if lit != now {
            lit = now
        }
    }
}

/// Scrolls the page only as far as it takes to show all of the part marked with an id.
public struct ShowInScroll: Sendable {
    private let show: @MainActor (AnyHashable) -> Void

    init(_ show: @escaping @MainActor (AnyHashable) -> Void) {
        self.show = show
    }

    @MainActor
    public func callAsFunction(_ id: some Hashable) {
        show(AnyHashable(id))
    }
}

extension EnvironmentValues {
    @Entry public var showInScroll = ShowInScroll { _ in }
}

extension View {
    /// This row in a `HeartRateScroll` is the exercise `id`'s, as its chart knows it.
    public func heartRateRow(_ id: String) -> some View {
        modifier(PlaceInScroll(place: .init(id: id), isExercise: true))
    }

    /// Marks one of the parts a `HeartRateScroll` shows together as `id` (`ShowInScroll`).
    func shownInScroll(as id: AnyHashable?, part: Int) -> some View {
        modifier(PlaceInScroll(place: id.map { .init(id: $0, part: part) }, isExercise: false))
    }
}

private struct PlaceInScroll: ViewModifier {
    let place: HeartRateLink.Place?
    let isExercise: Bool

    @Environment(HeartRateLink.self) private var link: HeartRateLink?
    @State private var last: ClosedRange<CGFloat>?

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: ClosedRange<CGFloat>.self) { proxy in
                let frame = proxy.frame(in: .named(HeartRateLink.space))
                return frame.minY ... max(frame.maxY, frame.minY)
            } action: { frame in
                last = frame
                put(frame)
            }
            // Back from a pushed screen it is where it was, which is no change.
            .onAppear {
                if let last {
                    put(last)
                }
            }
            .onDisappear {
                if let place {
                    link?.remove(place)
                }
            }
    }

    private func put(_ frame: ClosedRange<CGFloat>) {
        if let place {
            link?.put(place, isExercise: isExercise, at: frame)
        }
    }
}
