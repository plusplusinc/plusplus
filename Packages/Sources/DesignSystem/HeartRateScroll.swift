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
/// exercise's row says so too (`exerciseCard(_:isOpen:)`).
///
/// One exercise at a time opens in place (`ExerciseRow`, `PageScroll`), and stays lit while any of
/// it shows. The row tapped holds still while one above it shuts, and the page scrolls along with
/// what opens only as far as it takes to show it.
///
/// At the accessibility sizes, and in a window too short for both, the chart scrolls away with
/// the rest, and only a finger or opening one lights an exercise. What a tile opens (`ValueTiles`)
/// is shown the same way.
public struct HeartRateScroll<Header: View, Rows: View>: View {
    private let trace: HeartRateTrace?
    @Binding private var open: String?
    private let header: Header
    private let rows: Rows

    @State private var link = HeartRateLink()
    @State private var position = ScrollPosition()
    @State private var lift: CGFloat = 0
    /// Counts the page's moves, so one that another has taken over from doesn't end it.
    @State private var slides = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// The shortest area between the bars that the chart is pinned in.
    private static var leastHeight: CGFloat {
        480
    }

    public init(
        _ trace: HeartRateTrace?,
        open: Binding<String?>,
        @ViewBuilder header: () -> Header,
        @ViewBuilder rows: () -> Rows,
    ) {
        self.trace = trace
        _open = open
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
            .modifier(PageLift(lift: lift, link: link))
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
        .onAppear {
            link.scrollTo = { y in
                withTransaction(\.disablesAnimations, true) { position.scrollTo(y: y) }
            }
        }
        .environment(link)
        .environment(\.pageScroll, PageScroll(
            open: toggle,
            makeGrow: grow,
            makeStep: step,
            pick: { link.fix($0) },
        ))
    }

    private func toggle(_ id: String) {
        let next = open == id ? nil : id
        let (y, lifted) = link.open(next, from: id)
        slides += 1
        withTransaction(\.disablesAnimations, true) {
            lift = reduceMotion ? 0 : lifted
            if lifted != 0 {
                position.scrollTo(y: y)
            }
        }
        grow(next) {
            open = next
            lift = 0
        }
    }

    private func grow(_ id: AnyHashable?, _ change: () -> Void) {
        link.growing = id
        withAnimation(reduceMotion ? nil : .unfold, change) {
            // The next to grow may have started.
            if link.growing == id {
                link.growing = nil
            }
        }
    }

    /// The page's height is reported as it will be from the first frame, though the scroll view
    /// can't yet be scrolled that far: so the page is drawn where it is going as it grows there,
    /// and scrolled to it once it has.
    private func step(_ id: AnyHashable?, _ change: () -> Void) {
        link.growing = nil
        slides += 1
        let slide = slides
        withAnimation(reduceMotion ? nil : .unfold, change)
        // On a later turn of the run loop, with that height in.
        Task {
            guard slide == slides else { return }
            let now = link.scroll
            let y = id.map { link.scroll(toShow: $0, lift: 0) ?? now.y }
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
                    position.scrollTo(y: link.scroll.y - lift)
                    lift = 0
                }
            }
        }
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
        link.growing = nil
        guard let y = link.scroll(toShow: id, lift: link.lift) else { return }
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
                picked: link.picked(in: trace),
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

/// What a row of the page asks of it.
public struct PageScroll {
    fileprivate let open: @MainActor (String) -> Void
    fileprivate let makeGrow: @MainActor (AnyHashable?, () -> Void) -> Void
    fileprivate let makeStep: @MainActor (AnyHashable?, () -> Void) -> Void
    fileprivate let pick: @MainActor (Int?) -> Void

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

    /// Picks out the set being put right in the chart, by its mark's id, or none.
    public func fix(_ mark: Int?) {
        pick(mark)
    }
}

extension EnvironmentValues {
    @Entry public var pageScroll = PageScroll(
        open: { _ in },
        makeGrow: { _, change in change() },
        makeStep: { _, change in change() },
        pick: { _ in },
    )
    /// The exercise whose row this is in.
    @Entry var exerciseInScroll: String?
}

extension View {
    /// This row in a `HeartRateScroll` is the exercise `id`'s, as its chart knows it.
    func heartRateRow(_ id: String) -> some View {
        modifier(PlaceInScroll(place: .init(id: id), isExercise: true))
    }

    /// Marks one of the parts a `HeartRateScroll` shows together as `id` (`PageScroll`).
    public func shownInScroll(as id: AnyHashable?, part: Int = 0) -> some View {
        modifier(PlaceInScroll(place: id.map { .init(id: $0, part: part) }, isExercise: false))
    }
}

extension View {
    /// Tells the page how tall this part of its exercise's row is, whatever of it shows.
    func tellsHeight(of part: ExercisePart) -> some View {
        modifier(PartHeight(part: part))
    }
}

private struct PartHeight: ViewModifier {
    let part: ExercisePart

    @Environment(HeartRateLink.self) private var link: HeartRateLink?
    @Environment(\.exerciseInScroll) private var exercise

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
            if let exercise {
                link?.put($0, of: part, in: exercise)
            }
        }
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
