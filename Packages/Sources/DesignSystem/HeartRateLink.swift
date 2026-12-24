import SwiftUI

/// What ties a page's list to its chart: where its rows are, and which exercise is lit.
@Observable
final class HeartRateLink {
    /// What is where: a row, or one of the parts that show as one.
    struct Place: Hashable {
        let id: AnyHashable
        var part = 0
    }

    nonisolated static let space = "page"

    /// The exercise lit: the one a finger picked, else the one open while any of it shows, else
    /// the one being read.
    private(set) var lit: String?
    /// The set a finger picked, until the list is scrolled by hand.
    private(set) var mark: HeartRateTrace.Mark?
    /// The mark of the set being put right in the exercise open.
    private(set) var fixing: HeartRateTrace.Mark.ID?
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
    /// How far down the page is drawn from where it is scrolled to (`PageLift`).
    @ObservationIgnored var lift: CGFloat = 0
    /// What is kept in view as it grows, until something else moves the page, and the scroll that
    /// does it.
    @ObservationIgnored var growing: AnyHashable?
    @ObservationIgnored var scrollTo: (CGFloat) -> Void = { _ in }
    /// Where the page was last asked to scroll for that.
    @ObservationIgnored private var asked: CGFloat = 0
    /// The exercise open.
    @ObservationIgnored private(set) var open: String?
    /// How tall what each exercise opens is, and the lines its row shows only while shut.
    @ObservationIgnored private var opened: [String: CGFloat] = [:]
    @ObservationIgnored private var shutLines: [String: CGFloat] = [:]
    @ObservationIgnored private var read: String?
    /// Whether one was shut and the page not scrolled since: none is being read for that.
    @ObservationIgnored private var isAtRest = false
    @ObservationIgnored private var places: [Place: ClosedRange<CGFloat>] = [:]
    @ObservationIgnored private var exercises: Set<String> = []
    @ObservationIgnored private(set) var scroll = ReadingLine.Scroll(y: 0, endY: 0, height: 0)
    @ObservationIgnored private var leastHeight: CGFloat = 0

    func scrolled(to extent: ScrollExtent, leastHeight: CGFloat) {
        let last = scroll
        scroll = .init(y: extent.scrolledY, endY: extent.endY, height: extent.containerHeight)
        self.leastHeight = leastHeight
        follow()
        // Not for a scroll nothing here asked for, as VoiceOver's: that would pull it back.
        if scroll.endY != last.endY || scroll.height != last.height
            || abs(scroll.y - asked) <= ScrollExtent.slack
        {
            keepUp()
        }
    }

    /// A finger scrolling the list takes over from what one picked in the chart.
    func scrolledByHand() {
        growing = nil
        isAtRest = false
        guard !isTouched else { return }
        pick(nil)
        follow()
    }

    /// Picks a set, or none.
    func pick(_ mark: HeartRateTrace.Mark?) {
        guard self.mark != mark else { return }
        self.mark = mark
        follow()
    }

    /// The set being put right in the exercise open, or none.
    func fix(_ mark: HeartRateTrace.Mark.ID?) {
        if fixing != mark {
            fixing = mark
        }
    }

    /// What the chart has picked out of `trace`: by its id, as a set put right reads anew.
    func picked(in trace: HeartRateTrace) -> HeartRateTrace.Mark? {
        let id = mark?.id ?? (lit == open ? fixing : nil)
        return trace.marks.first { $0.id == id }
    }

    /// Opens the exercise `id`, or none, shutting the one open, and gives where to scroll to at
    /// once and how far down from there to draw the page (`PageLift`), for the row tapped, `row`,
    /// to hold still on the screen while what is above it shuts, as the lift runs to 0. Scrolled
    /// too near the top for that, the row comes up the rest of the way with what shut.
    func open(_ id: String?, from row: String) -> (y: CGFloat, lift: CGFloat) {
        let last = open
        let shuts = last.map { max((opened[$0] ?? 0) - (shutLines[$0] ?? 0), 0) } ?? 0
        let isAbove = last.flatMap { places[Place(id: $0)] }.map {
            $0.lowerBound < places[Place(id: row)]?.lowerBound ?? 0
        } ?? false
        open = id
        fixing = nil
        mark = nil
        growing = id
        isAtRest = id == nil
        follow()
        var y = scroll.y - lift - (isAbove ? shuts : 0)
        if id == nil {
            // Nothing opens to take its room, so the page may end short of here.
            y = min(y, scroll.endY - shuts)
        }
        y = max(y, 0)
        asked = y
        return (y, lift + y - scroll.y)
    }

    func put(_ place: Place, isExercise: Bool, at frame: ClosedRange<CGFloat>) {
        places[place] = frame
        if isExercise, let id = place.id.base as? String {
            exercises.insert(id)
        }
        follow()
        if place.id == growing {
            keepUp()
        }
    }

    func put(_ height: CGFloat, of part: ExercisePart, in exercise: String) {
        switch part {
        case .opened: opened[exercise] = height
        case .shutLines: shutLines[exercise] = height
        }
    }

    private func keepUp() {
        guard let growing, let y = scroll(toShow: growing, lift: lift) else { return }
        asked = y
        scrollTo(y)
    }

    func remove(_ place: Place) {
        places[place] = nil
        if let id = place.id.base as? String {
            exercises.remove(id)
        }
    }

    /// Where to scroll to show the row or the part of one known as `id`, clear of the chart as it
    /// is once pinned, the page drawn `lift` down from there; nil where it shows.
    func scroll(toShow id: AnyHashable, lift: CGFloat) -> CGFloat? {
        let parts = places.filter { $0.key.id == id && $0.value.lowerBound < $0.value.upperBound }
            .values
        guard let top = parts.map(\.lowerBound).min(), let foot = parts.map(\.upperBound).max()
        else { return nil }
        return ReadingLine.scroll(
            toShow: top + lift ... foot + lift,
            from: scroll,
            // And clear of the fade at its foot.
            covered: isPinned ? pinnedHeight + Spacing.md : 0,
        )
    }

    /// Whether any of the exercise open is on the screen, under the chart.
    private var isOpenShowing: Bool {
        guard let place = open.flatMap({ places[Place(id: $0)] }) else { return false }
        return place.upperBound + lift > scroll.y + (isPinned && hasChart ? pinnedHeight : 0)
            && place.lowerBound + lift < scroll.y + scroll.height
    }

    private func follow() {
        let pins = !isLarge && scroll.height >= leastHeight
        if isPinned != pins {
            isPinned = pins
        }
        let rows = exercises.compactMap { id in places[Place(id: id)].map { (id: id, place: $0) } }
            .sorted { $0.place.lowerBound < $1.place.lowerBound }
        read = pins && hasChart && !isAtRest ? ReadingLine
            .row(in: rows, at: scroll, current: read) : nil
        let now = mark?.exercise ?? (isOpenShowing ? open : read)
        if lit != now {
            lit = now
        }
    }
}

/// The parts of an exercise's row that are there only while it is open, or only while it is shut.
enum ExercisePart {
    case opened
    case shutLines
}

/// The page drawn `lift` below where it is scrolled to. Animatable, so it is worked out frame by
/// frame with the folds it makes up for: as an offset, it would run ahead of them.
struct PageLift: ViewModifier, Animatable {
    var lift: CGFloat
    let link: HeartRateLink

    nonisolated var animatableData: CGFloat {
        get { lift }
        set { lift = newValue }
    }

    func body(content: Content) -> some View {
        link.lift = lift
        return content.offset(y: lift)
    }
}
