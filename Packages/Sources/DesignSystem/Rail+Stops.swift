import SwiftUI

// Where a pulse sets off and lands: the rows' nodes, and a rest open under a row, where the dot
// waits for the rest's length.

extension Rail {
    /// The pulse on its way, and the dot waiting at a rest.
    @ViewBuilder
    func pulseRun(_ nodes: [AnyHashable: Anchor<CGPoint>], in proxy: GeometryProxy) -> some View {
        RailPulseRun(
            route: pulse.flatMap { route($0.from, $0.to, nodes, in: proxy) },
            way: pulse?.way ?? .down,
            run: pulse?.run ?? 0,
            leavesNode: pulse?.from.isNode ?? true,
            joinsNode: pulse?.to.isNode ?? true,
        )
        if let restDot, let center = point(of: .rest(in: restDot), nodes, in: proxy) {
            // Comes and goes with the moves' pulses, never faded on their animations: lit
            // under the plop as one lands, gone as the next sets off over it.
            RestDot(center: center).transition(.identity)
        }
    }

    /// The way from `fromStop` to `toStop` for a pulse: up a superset's loop to its first member,
    /// from a later one in the same superset, on up the rail from the first member's node to the
    /// round's rest above it; straight along the rail otherwise, to or from a rest included.
    func route(
        _ fromStop: RailStop<RowID>,
        _ toStop: RailStop<RowID>,
        _ nodes: [AnyHashable: Anchor<CGPoint>],
        in proxy: GeometryProxy,
    ) -> RailRoute? {
        guard let from = point(of: fromStop, nodes, in: proxy),
              let to = point(of: toStop, nodes, in: proxy)
        else { return nil }
        let ids = data.map(\.id)
        guard fromStop.isNode,
              let start = ids.firstIndex(of: toStop.row),
              let end = ids.firstIndex(of: fromStop.row),
              start < end, ids[start ..< end].allSatisfy(links.contains),
              let node = point(of: .node(toStop.row), nodes, in: proxy)
        else { return .line(from: from, to: to) }
        let loop = RailRoute.loop(
            from: from,
            to: node,
            x: pen.runX(nodeX: from.x),
            radius: pen.radius,
        )
        return toStop.isNode ? loop : RailRoute(loop.points + [to])
    }

    /// Where `stop` is on each frame: a row's node; or, for a rest, on the rail's line through the
    /// row's node, as high as the rest reports it (`View.restStop(_:)`).
    func point(
        of stop: RailStop<RowID>,
        _ nodes: [AnyHashable: Anchor<CGPoint>],
        in proxy: GeometryProxy,
    ) -> CGPoint? {
        guard let node = nodes[AnyHashable(stop.row)].map({ proxy[$0] }) else { return nil }
        guard case let .rest(row) = stop else { return node }
        return nodes[AnyHashable(RestStopKey(row: AnyHashable(row)))].map { CGPoint(
            x: node.x,
            y: proxy[$0].y,
        ) }
    }
}

/// A row's rest stop among the rows' nodes (`RowNodes`), apart from its node.
struct RestStopKey: Hashable {
    let row: AnyHashable
}

/// The rest stops in a view: a rest open, or opening or closing, under a row's label or above it.
struct RestStops: PreferenceKey {
    static let defaultValue: [Anchor<CGPoint>] = []

    static func reduce(value: inout [Anchor<CGPoint>], nextValue: () -> [Anchor<CGPoint>]) {
        value += nextValue()
    }
}

extension View {
    /// Reports this view's center as its row's rest stop while `isShown`: as high as the dot
    /// waits there.
    func restStop(_ isShown: Bool) -> some View {
        anchorPreference(key: RestStops.self, value: .center) { isShown ? [$0] : [] }
    }

    /// Reports a rail row's rest stop by the row's id, among the nodes (`RowNodes`).
    func reportingRestStop(of id: some Hashable) -> some View {
        backgroundPreferenceValue(RestStops.self) { stops in
            Color.clear.preference(
                key: RowNodes.self,
                value: stops.first.map { [AnyHashable(RestStopKey(row: AnyHashable(id))): $0] }
                    ?? [:],
            )
        }
    }
}

/// The workout's dot waiting at a rest: the current node's size and steady green, alone on the
/// rail's line.
struct RestDot: View {
    let center: CGPoint
    @ScaledMetric(relativeTo: .body) private var size = currentNodeSize

    var body: some View {
        Circle()
            .fill(.pp(.accent))
            .frame(width: size, height: size)
            .position(center)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
