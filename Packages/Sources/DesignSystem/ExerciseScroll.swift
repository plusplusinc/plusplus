import SwiftUI

/// A finished workout's page: a header, its heart rate where there is any (`HeartRateChart`), and
/// its exercises, scrolled as one.
///
/// The chart goes up with the page as far as the bar and stays there, as a list's section header
/// does, and is one, the rows going under it and out in a short fade. Its size never changes. As
/// the page scrolls it lights the part of the line whose exercises show, and that alone is redrawn
/// (`HeartRateLight`). At the accessibility sizes, and in a window too short for both, it scrolls
/// away with the rest.
///
/// One exercise at a time opens in place (`ExerciseRow`, `PageScroll`). The row tapped holds still
/// while one above it shuts, and the page scrolls along with what opens only as far as it takes to
/// show it. One opened by a touch on its part of the chart comes to just under it, unless it is in
/// view. What a tile opens (`ValueTiles`) is shown the same way.
public struct ExerciseScroll<Header: View, Rows: View>: View {
    private let trace: HeartRateTrace?
    private let isChartShown: Bool
    @Binding private var open: String?
    private let header: Header
    private let rows: Rows

    @State private var keeper = ScrollKeeper()
    @State private var position = ScrollPosition()
    @State private var lift: CGFloat = 0
    /// Counts the page's moves, so one that another has taken over from doesn't end it.
    @State private var slides = 0
    @State private var isTall = true
    @State private var headerHeight: CGFloat = 0
    @State private var chartHeight: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// `isChartShown` is false while the chart has its room but is yet to come in.
    public init(
        _ trace: HeartRateTrace?,
        isChartShown: Bool = true,
        open: Binding<String?>,
        @ViewBuilder header: () -> Header,
        @ViewBuilder rows: () -> Rows,
    ) {
        self.trace = trace
        self.isChartShown = isChartShown
        _open = open
        self.header = header()
        self.rows = rows()
    }

    /// Farther than the page can be pulled past its end.
    private static var spare: CGFloat { 1000 }

    private var isPinned: Bool {
        isTall && !dynamicTypeSize.isAccessibilitySize
    }

    public var body: some View {
        ScrollView {
            // Lazy only for its pinned header: each part is one view.
            LazyVStack(
                alignment: .leading,
                spacing: 0,
                pinnedViews: isPinned ? .sectionHeaders : [],
            ) {
                header
                    .padding(.horizontal, Spacing.md)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                        headerHeight = $0
                    }
                    // Over the chart's ground, which reaches up past the bar.
                    .zIndex(1)
                Section {
                    rows
                        .padding(.horizontal, Spacing.md)
                        // Pulled past its end, the section would take the chart off with it.
                        .padding(.bottom, Self.spare)
                } header: {
                    chart
                }
            }
            .padding(.bottom, -Self.spare)
            .coordinateSpace(.named(ScrollKeeper.space))
            .modifier(PageLift(lift: lift, keeper: keeper))
        }
        .scrollPosition($position)
        .onScrollGeometryChange(for: ScrollExtent.self) { ScrollExtent($0) } action: {
            keeper.scrolled(to: $1)
            isTall = $1.containerHeight >= ScrollKeeper.leastHeight
        }
        .onScrollPhaseChange { _, phase in
            switch phase {
            // A finger takes over, or a tap on the status bar.
            case .interacting, .animating: keeper.growing = nil
            default: break
            }
        }
        .onChange(of: isPinned, initial: true) { keeper.isPinned = $1 }
        .onChange(of: headerHeight ... headerHeight + chartHeight, initial: true) {
            keeper.chart = $1
        }
        .onChange(of: trace?.exercises.map(\.id) ?? [], initial: true) { keeper.exercises = $1 }
        .onAppear {
            keeper.scrollTo = { y in
                withTransaction(\.disablesAnimations, true) { position.scrollTo(y: y) }
            }
        }
        .environment(\.scrollKeeper, keeper)
        .environment(\.pageScroll, PageScroll(open: toggle, makeGrow: grow, makeStep: step))
    }

    /// Heart rate that comes once the page shows opens the chart's room.
    private var chart: some View {
        Fold(isOpen: trace != nil) {
            if let trace {
                HeartRateChart(trace, open: open, light: keeper.light, onOpen: openFromChart)
                    .padding(.horizontal, Spacing.md)
                    .padding(.top, Spacing.sm)
                    .padding(.bottom, ChartGround.fade)
                    .opacity(isChartShown ? 1 : 0)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { chartHeight = $0 }
        .background { ChartGround().opacity(trace == nil ? 0 : 1) }
    }

    private func openFromChart(_ id: String) {
        guard open == id else {
            toggle(id, toTop: true)
            return
        }
        if let y = keeper.y(toTop: id) {
            withAnimation(reduceMotion ? nil : .scroll) { position.scrollTo(y: y) }
        }
    }

    private func toggle(_ id: String) {
        toggle(id, toTop: false)
    }

    private func toggle(_ id: String, toTop: Bool) {
        let next = open == id ? nil : id
        let (y, lifted) = keeper.open(next, from: id, toTop: toTop)
        slides += 1
        withTransaction(\.disablesAnimations, true) {
            lift = reduceMotion ? 0 : lifted
            if lifted != 0 {
                position.scrollTo(y: y)
            }
        }
        withAnimation(reduceMotion ? nil : .unfold) {
            open = next
            lift = 0
        }
    }

    private func grow(_ id: AnyHashable?, _ change: () -> Void) {
        keeper.growing = id
        withAnimation(reduceMotion ? nil : .unfold, change)
    }

    /// The page's height is reported as it will be from the first frame, though the scroll view
    /// can't yet be scrolled that far: so the page is drawn where it is going as it grows there,
    /// and scrolled to it once it has.
    private func step(_ id: AnyHashable?, _ change: () -> Void) {
        keeper.growing = nil
        slides += 1
        let slide = slides
        withAnimation(reduceMotion ? nil : .unfold, change)
        // On a later turn of the run loop, with that height in.
        Task {
            guard slide == slides else { return }
            let now = keeper.scroll
            let y = id.map { keeper.y(toShow: $0, lift: 0) ?? now.y }
                ?? min(now.y - lift, now.endY)
            guard !reduceMotion else {
                position.scrollTo(y: y)
                return
            }
            withAnimation(.unfold, completionCriteria: .removed) {
                lift = now.y - y
            } completion: {
                guard slide == slides, lift != 0 else { return }
                withTransaction(\.disablesAnimations, true) {
                    position.scrollTo(y: keeper.scroll.y - lift)
                    lift = 0
                }
            }
        }
    }
}

/// The screen's own color behind the chart and up past the bar, fading out in the room at its foot:
/// so a card just under it at rest is whole.
private struct ChartGround: View {
    static let fade = Spacing.sm + Spacing.xs
    /// More than any bar's.
    private static let above: CGFloat = 200

    var body: some View {
        VStack(spacing: 0) {
            Color.pp(.background)
                .padding(.top, -Self.above)
            LinearGradient(
                colors: [.pp(.background), .pp(.background).opacity(0)],
                startPoint: .top,
                endPoint: .bottom,
            )
            .frame(height: Self.fade)
            .allowsHitTesting(false)
        }
        .accessibilityHidden(true)
    }
}

/// What a row of the page asks of it.
public struct PageScroll {
    fileprivate let open: @MainActor (String) -> Void
    fileprivate let makeGrow: @MainActor (AnyHashable?, () -> Void) -> Void
    fileprivate let makeStep: @MainActor (AnyHashable?, () -> Void) -> Void

    /// Opens the exercise `id`, shutting the one open, or shuts it.
    func toggle(_ id: String) {
        open(id)
    }

    /// Makes `change`, which opens a `Fold` in the part marked `id`, in the page's own motion, and
    /// scrolls along only as far as it takes to show all of it; with nil, scrolls nowhere.
    public func grow(_ id: AnyHashable?, _ change: () -> Void) {
        makeGrow(id, change)
    }

    /// The same for a `ValueRow`'s stepper, whose row is where it ends up from the first frame.
    public func step(_ id: AnyHashable?, _ change: () -> Void) {
        makeStep(id, change)
    }
}

extension EnvironmentValues {
    @Entry public var pageScroll = PageScroll(
        open: { _ in },
        makeGrow: { _, change in change() },
        makeStep: { _, change in change() },
    )
    @Entry var scrollKeeper: ScrollKeeper?
    /// The exercise whose row this is in.
    @Entry var exerciseInScroll: String?
}

extension View {
    /// Marks one of the parts an `ExerciseScroll` shows together as `id` (`PageScroll`).
    public func shownInScroll(as id: AnyHashable?, part: Int = 0) -> some View {
        modifier(PlaceInScroll(place: id.map { .init(id: $0, part: part) }))
    }

    /// Tells the page how tall this part of its exercise's row is, whatever of it shows.
    func tellsHeight(of part: ExercisePart) -> some View {
        modifier(PartHeight(part: part))
    }
}

private struct PartHeight: ViewModifier {
    let part: ExercisePart

    @Environment(\.scrollKeeper) private var keeper
    @Environment(\.exerciseInScroll) private var exercise

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
            if let exercise {
                keeper?.put($0, of: part, in: exercise)
            }
        }
    }
}

private struct PlaceInScroll: ViewModifier {
    let place: ScrollKeeper.Place?

    @Environment(\.scrollKeeper) private var keeper
    @State private var last: ClosedRange<CGFloat>?

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: ClosedRange<CGFloat>.self) { proxy in
                let frame = proxy.frame(in: .named(ScrollKeeper.space))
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
                    keeper?.remove(place)
                }
            }
    }

    private func put(_ frame: ClosedRange<CGFloat>) {
        if let place {
            keeper?.put(place, at: frame)
        }
    }
}
