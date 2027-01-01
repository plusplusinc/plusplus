import SwiftUI

// A hold on a row's node: the rows stay put while the finger passes over them, the rows from the
// held one to the one under the finger sitting in one well, and a drop makes them one group, its
// loop flashing in `railJoin`.

extension Rail {
    /// The rows joined to the next as they show: a regroup's preview, the held row's slot, or
    /// `links`.
    var shownJoined: Set<RowID> {
        if let grouping = regrouping?.shown {
            return grouping.links
        }
        guard let drag else { return links }
        return RailDrag.joined(
            data.map(\.id),
            joined: links,
            moving: drag.lifted,
            to: drag.shownSlot,
        )
    }

    /// The rows done once as they show, `ids` in the order they do: a regroup's preview, the held
    /// row's slot, or `doneOnce`.
    func shownDoneOnce(_ ids: [RowID]) -> Set<RowID> {
        if let grouping = regrouping?.shown {
            return grouping.doneOnce
        }
        guard let drag else { return doneOnce }
        return RailDrag.doneOnce(
            doneOnce,
            holding: drag.lifted,
            groups: RailDrag.groups(ids, joined: shownJoined),
        )
    }

    var groups: [RowID: Int] {
        RailDrag.groups(data.map(\.id), joined: links)
    }

    /// The rows' stretch on the rail: from the first one's top to the last one's bottom, in the
    /// rail's space.
    func stretch(_ rows: Set<RowID>) -> ClosedRange<CGFloat>? {
        let tops = RailDrag.tops(restRuns)
        let ends = rows.compactMap { id in tops[id].map { ($0, $0 + (heights.byID[id] ?? 0)) } }
        guard let top = ends.map(\.0).min(), let bottom = ends.map(\.1).max() else { return nil }
        return top ... bottom
    }

    /// Holds a row's node: the rows stay put, and the drag draws a group.
    func holdNode(_ id: RowID, at finger: RailDrag.Finger) {
        regrouping = RailRegroupState(
            held: id,
            reach: id,
            fingerY: finger.inRail,
            pickedUp: regroup?.pickUp(id) ?? [id],
        )
        lifts += 1
        // The list scrolling under a still finger carries it over the rows.
        edges?.lift(at: finger.inScrollView) { distance, _ in
            regrouping?.fingerY += distance
            reachFinger()
        }
    }

    /// Follows the finger holding a node: over a bar, where a drop makes nothing, the preview
    /// fades, and comes back as the finger returns over the rows.
    func moveNodeFinger(to finger: RailDrag.Finger) {
        regrouping?.fingerY = finger.inRail
        edges?.move(to: finger.inScrollView)
        let overBar = isOverBar(finger)
        if overBar != regrouping?.isOverBar {
            withAnimation(reduceMotion ? nil : .nudge) {
                regrouping?.isOverBar = overBar
            }
        }
        reachFinger()
    }

    /// Previews what a drop on the row under the finger would make, with a tick when it changes.
    /// It reaches only the rows of the held one's card: no group spans two.
    func reachFinger() {
        let runs = restRuns
        guard let held = regrouping, let regroup,
              let run = runs.first(where: { $0.rows.contains { $0.id == held.held } }),
              let reach = RailDrag.reach(
                  fingerY: held.fingerY,
                  rows: run.rows,
                  from: run.rows.first.flatMap { RailDrag.tops(runs)[$0.id] } ?? 0,
                  current: held.reach,
              ),
              reach != held.reach
        else { return }
        let grouping = reach == held.held ? nil : regroup.preview(held.held, reach)
        withAnimation(reduceMotion ? nil : .nudge) {
            regrouping?.reach = reach
            regrouping?.grouping = grouping
        }
        // Over a bar the preview isn't shown, so its changes aren't felt either.
        if grouping != held.grouping, !held.isOverBar {
            ticks += 1
        }
    }

    /// Lets go of a held node: a drop commits what it previewed, with a light impact, and the
    /// group's loop flashes in `railJoin` as a new node does, but not with Reduce Motion. Going
    /// back, nothing changes, and the field fades.
    func letGoOfNode(_ held: RailRegroupState<RowID>, goingBack: Bool) {
        guard !goingBack, let grouping = held.grouping else {
            withAnimation(reduceMotion ? nil : .nudge) { regrouping = nil }
            return
        }
        withAnimation(reduceMotion ? nil : .nudge) {
            regroup?.commit(held.held, held.reach)
            regrouping = nil
        }
        if !reduceMotion {
            for id in grouping.superset {
                flashes[id, default: 0] += 1
            }
        }
        lifts += 1
    }

    /// The well behind the rows a held node spans, as a superset's rows sit in, the one well that
    /// shows while a node is held. It fades in as the press lands (`HeldWellFill`), as the held
    /// row's well does as its card rises. Over a bar it fades, as a drop there makes nothing, and
    /// it fades as the node is let go, before the new group's loop flashes.
    @ViewBuilder
    func spanField() -> some View {
        if let held = regrouping, let rows = stretch(held.field),
           let outline = wellOutline(rows: rows)
        {
            GeometryReader { proxy in
                HeldWellFill(
                    outline: outline,
                    width: proxy.size.width,
                    isInCard: !cards.isEmpty,
                    isReleased: false,
                    hasRisen: isMoment,
                )
            }
            .opacity(held.isOverBar ? 0 : 1)
            .transition(.asymmetric(
                insertion: .identity,
                removal: .opacity.animation(
                    reduceMotion ? nil : .easeOut(duration: RailEntry.fieldFade),
                ),
            ))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
