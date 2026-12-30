import SwiftUI

/// How far an exercise is through its sets: done of total, the bars it shows, and the same in
/// words for VoiceOver, "2 of 3 sets done". For an exercise done one side at a time,
/// `sidesDone` is how many sides of the set after those done are in, 0 or 1; nil for any other.
public struct SetProgress: Equatable {
    public var done: Int
    public var total: Int
    public var sidesDone: Int?
    /// Which sets are done, from 0: the first `done`, but where an earlier one was taken back.
    public var doneSets: Set<Int>
    /// Which have their left side alone done.
    public var halfSets: Set<Int>
    public var spoken: String

    public init(
        done: Int,
        total: Int,
        sidesDone: Int? = nil,
        doneSets: Set<Int>? = nil,
        halfSets: Set<Int>? = nil,
        spoken: String,
    ) {
        self.done = done
        self.total = total
        self.sidesDone = sidesDone
        self.doneSets = doneSets ?? Set(0 ..< max(done, 0))
        self.halfSets = halfSets ?? []
        self.spoken = spoken
    }

    /// The first set not done, the one it is on while its exercise is current.
    var firstLeft: Int? {
        (0 ..< max(total, 0)).first { !doneSets.contains($0) }
    }

    /// Whether the side at `side`, 0 the left and 1 the right, of the set at `index` is done.
    func isDone(set index: Int, side: Int) -> Bool {
        doneSets.contains(index) || side == 0 && halfSets.contains(index)
            || index == firstLeft && side < sidesDone ?? 0
    }
}

/// One short bar per set, side by side, at a row's detail line: the sets done filled `done`
/// purple, the rest `toDo` gray. A set done one side at a time is a pair of half bars, left
/// then right, a hair apart in the room of one bar, each purple once its side is done. Sized
/// with the detail line's text. With Differentiate Without Color on, a set to do is an outline.
public struct SetBars: View {
    private let progress: SetProgress

    @ScaledMetric(relativeTo: .subheadline) private var width: CGFloat = 9
    @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 5
    @ScaledMetric(relativeTo: .subheadline) private var gap: CGFloat = 3
    @ScaledMetric(relativeTo: .subheadline) private var pairGap: CGFloat = 1
    @ScaledMetric(relativeTo: .subheadline) private var corner: CGFloat = 1.5

    public init(_ progress: SetProgress) {
        self.progress = progress
    }

    public var body: some View {
        HStack(spacing: gap) {
            ForEach(0 ..< max(progress.total, 0), id: \.self) { index in
                if progress.sidesDone == nil {
                    bar(isDone: progress.doneSets.contains(index), width: width)
                } else {
                    HStack(spacing: pairGap) {
                        ForEach(0 ..< 2, id: \.self) { side in
                            bar(
                                isDone: progress.isDone(set: index, side: side),
                                width: (width - pairGap) / 2,
                            )
                        }
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func bar(isDone: Bool, width: CGFloat) -> some View {
        SolidOrOutline(
            shape: RoundedRectangle(cornerRadius: corner),
            color: isDone ? .done : .toDo,
            isSolid: isDone,
        )
        .frame(width: width, height: height)
    }
}

/// The current exercise's sets as a bar of segments across its text column, one per set, of
/// equal widths, `gap` apart: the sets done `done` purple, the set it is on green, as its node
/// is, while `isOnSet`, and the sets to come the rail's gray, as the numbers under them are
/// (`rail`). Resting between sets, no segment is green: the set just done has turned
/// purple and the next is still to come. One view per segment, so a segment changing color
/// changes its fill in place, on the change's animation. With many sets the segments narrow,
/// the gaps kept.
///
/// A set done one side at a time is a pair of segments, left then right, a hair apart, with
/// the pairs further apart than plain sets are: the side it is on green, a side done purple.
///
/// With Differentiate Without Color on, a segment to come is an outline, and the one it is on is
/// thicker than those done, as the current exercise's node is larger than the others.
struct SetSegments: View {
    let progress: SetProgress
    let isOnSet: Bool

    @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 4

    /// Between the two sides of a set, and between two sets done a side at a time.
    @ScaledMetric(relativeTo: .subheadline) private var pairGap: CGFloat = 1.5
    @ScaledMetric(relativeTo: .subheadline) private var pairsGap = Self.pairsGap

    static let pairsGap: CGFloat = 6

    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiates

    var body: some View {
        let isPerSide = progress.sidesDone != nil
        HStack(spacing: isPerSide ? pairsGap : Spacing.xs) {
            ForEach(0 ..< max(progress.total, 0), id: \.self) { index in
                if isPerSide {
                    HStack(spacing: pairGap) {
                        ForEach(0 ..< 2, id: \.self) { side in
                            segment(color(index, side: side))
                        }
                    }
                } else {
                    segment(color(index, side: 0))
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func segment(_ color: ColorToken) -> some View {
        SolidOrOutline(shape: Capsule(), color: color, isSolid: color != .rail)
            // Past its own room, so nothing around it moves.
            .padding(.vertical, differentiates && color == .accent ? -height / 2 : 0)
            .frame(maxWidth: .infinity)
            .frame(height: height)
    }

    private func color(_ index: Int, side: Int) -> ColorToken {
        if progress.isDone(set: index, side: side) {
            return .done
        }
        let isCurrent = index == progress.firstLeft && side == progress.sidesDone ?? 0
        return isOnSet && isCurrent ? .accent : .rail
    }
}

/// A mark filled in its color. With Differentiate Without Color on, only an `isSolid` one is, and
/// any other is its outline, so what is done and what is left read apart by shape.
struct SolidOrOutline<S: InsettableShape>: View {
    let shape: S
    let color: ColorToken
    let isSolid: Bool

    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiates

    var body: some View {
        shape
            .fill(.pp(color))
            .opacity(differentiates && !isSolid ? 0 : 1)
            .overlay {
                if differentiates {
                    shape.strokeBorder(.pp(color), lineWidth: 1)
                }
            }
    }
}

#Preview {
    VStack(alignment: .trailing, spacing: Spacing.md) {
        SetBars(SetProgress(done: 2, total: 3, spoken: ""))
        SetBars(SetProgress(done: 5, total: 8, spoken: ""))
        SetBars(SetProgress(done: 4, total: 6, sidesDone: 1, spoken: ""))
        SetSegments(progress: SetProgress(done: 1, total: 3, spoken: ""), isOnSet: true)
        SetSegments(progress: SetProgress(done: 1, total: 3, spoken: ""), isOnSet: false)
        SetSegments(progress: SetProgress(done: 4, total: 12, spoken: ""), isOnSet: true)
        SetSegments(
            progress: SetProgress(done: 0, total: 3, sidesDone: 1, spoken: ""),
            isOnSet: true,
        )
        SetSegments(
            progress: SetProgress(done: 1, total: 3, sidesDone: 0, spoken: ""),
            isOnSet: false,
        )
    }
    .padding()
    .background(Color.pp(.background))
}
