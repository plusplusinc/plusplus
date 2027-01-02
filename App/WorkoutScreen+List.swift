import DesignSystem
import SwiftUI
import WorkoutStore

/// The screen's list: the title and what is under it, and the exercises on their rail.
extension WorkoutScreen {
    /// The workout to edit or in progress.
    var list: some View {
        let generatedName = generatedName
        // Read once here, so the rows' closure holds them as values: a list crossfading out keeps
        // drawing its rows with what it had, rather than the workout it is fading into.
        let currentID = currentID
        let shown = shown
        let drawn = shown?.workout ?? drawnWorkout
        let rows = rowParts(of: drawn, in: shown, current: currentID)
        let growing = growingID(in: shown, current: currentID)
        let tracking = RowTracking(
            list: listChanges,
            isOn: shown != nil || isStarting,
            growing: growing,
            in: landingSection(of: growing),
            comingUp: comingUp,
            swapped: swapHold?.row.id,
            parts: session.parts,
        )
        let onMove: ((WorkoutExercise.ID, RailSlot<WorkoutExercise.ID>) -> Void)? =
            tracking.canReorder ? { move($0, to: $1) } : nil
        let underBar = underBarCut
        let captionInPlace = captionInPlace(in: shown, current: currentID, rows: rows)
        return ScrollView {
            // One over the other, as a crossfade has them: in the scroll view's own stack, the
            // list coming in and the one going stood one after the other.
            ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    title(suggesting: generatedName)
                    underTitle
                    Rail(
                        drawn.exercises,
                        links: drawn.joinedToNext,
                        doneOnce: shown?.doneOnce ?? drawn.doneOnce,
                        arriving: arriving,
                        current: litID,
                        done: shown?.finishedRows ?? [],
                        isSetHeld: heldSet != nil,
                        pulse: railPulse,
                        restDot: restDotRow,
                        isMoving: isMovingOn || cardChange != nil || swapHold != nil,
                        cards: sectionCards(of: drawn),
                        cardViews: sectionViews(isWorkingOut: shown != nil, tracking: tracking),
                        onMove: onMove,
                        regroup: onMove == nil ? nil : regroup,
                        menu: rowMenu,
                    ) { item in
                        listRow(
                            item,
                            current: currentID,
                            parts: rows[item.id],
                            in: shown,
                            tracking: tracking,
                        )
                    } end: {
                        VStack(spacing: 0) {
                            addSectionButton(isWorkingOut: shown != nil)
                            FloatingButtonRoom()
                                .onGeometryChange(for: CGFloat.self) {
                                    $0.frame(in: .global).minY
                                } action: { listEnd.top = $0 }
                        }
                    }
                }
                .background(alignment: .top) { setsLineRoom }
                .padding(.horizontal, Spacing.md)
                // With the floating +'s room above it, so at the end of a long list the last row
                // scrolls clear of the +.
                .padding(.bottom, Spacing.md)
                // In the content, not a margin, so the visible height the row is sized from
                // stays.
                .roomToLand(top: landingRoomTop, fromMark: landsOnMark)
                .roomBelow(isMakingRoom || hasNamingRoom)
                // Outside the rail and the room under the list, which both read it.
                .listResizes(resizes)
                // When the keyboard rises, UIKit scrolls the focused field to sit at least 5pt
                // below the top of the visible area. Starting there keeps the title still. As
                // tall as a row's label inset, so a row's top in the room above is where the list
                // lands it (`landsOnMark`).
                .padding(.top, RailRowMetrics.verticalInset)
                // Inside the lift, so a row's place is where it lies in the content, as a scroll
                // position counts, and not where it is drawn as Start's grow runs the lift down.
                .coordinateSpace(.list)
                .clipShape(TopClip(height: underBar))
                .modifier(GrowthLift(lift: growthLift, shown: shownLift))
                // Crossfading, the changed list comes in already changed: only its fade
                // animates.
                .transaction { transaction in
                    if isCrossfading {
                        transaction.animation = nil
                        transaction.disablesAnimations = true
                    }
                }
                .id(listChanges)
                .transition(.opacity)
            }
            // Outside the list's identity, so the copy going out reads it too.
            .environment(\.captionInPlace, captionInPlace)
            // Outside it too, so a list rebuilt mid-hold reports its own rail's.
            .onPreferenceChange(RailHolding.self) { noteHold($0) }
        }
        .scrollPosition($scrollPosition)
        .railAutoscroll($scrollPosition)
        // Not the whole geometry: its insets settle in several passes of a push's first frame.
        .onScrollGeometryChange(for: ScrollExtent.self, of: ScrollExtent.init) { old, new in
            keepEndInView(from: old, to: new)
            keepEndPinned(from: old, to: new)
        }
        .onScrollPhaseChange { _, phase in
            isScrollingByHand = phase == .interacting || phase == .decelerating
            scrollBeat.phaseChanged(to: phase)
            settleWayBack()
        }
        .onScrollGeometryChange(for: Bool.self, of: Self.endIsInView(of:)) { isEndInView = $1 }
        .onScrollGeometryChange(for: ScrollExtent.self, of: ScrollExtent.init) { old, new in
            listScroll.y = new.scrolledY
            rowFrames.extent = new
            namingScrolled()
            scrollBeat.listMoved(to: new, asked: scrollPosition)
            // Back from past the top, where the key's role was held.
            if old.scrolledY < 0, new.scrolledY >= 0 {
                settleWayBack()
            }
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { listHeight = $0 }
        .onGeometryChange(for: CGFloat.self, of: ListEnd.barTop(of:)) { listEnd.barTop = $0 }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: {
            naming.listBottom = $0
        }
        .headerGround()
        .emptyNote("No exercises", isEmpty: isBlank)
        // Alongside the taps of what is in the list, which never reach below its end.
        .simultaneousGesture(SpatialTapGesture(coordinateSpace: .global).onEnded { tap in
            tappedList(at: tap.location)
        })
        .overlay(alignment: .top) { heartRateCard }
    }
}
