import DesignSystem
import Session
import SwiftUI
import WorkoutStore

extension WorkoutScreen {
    /// One row of the rail as the list draws it: its content, where it reports its place and
    /// frame, its tap, and its swipe. `current`, `parts`, `shown`, and `tracking` are the
    /// values the rows' closure holds (`screen`).
    func listRow(
        _ item: WorkoutExercise,
        current currentID: WorkoutExercise.ID?,
        parts: RowParts?,
        in shown: LiveWorkout?,
        tracking: RowTracking,
    ) -> some View {
        rowContent(item, current: currentID, parts: parts, canReorder: tracking.canReorder)
            .environment(\.exerciseMoveWay, moveWay)
            .environment(\.restSkips, restSkips)
            .environment(\.openSet, setOpener(for: item.id, current: currentID))
            .id(item.id)
            .topSpace(topSpace(of: item.id, current: currentID))
            // Only while it is read: as the list scrolls, every change redraws the screen. And
            // not from a list fading out as another comes in: each landed the scroll on its own
            // row, which moved the other's, without end.
            .reportingPlace(item.id == tracking.placing) { place in
                if tracking.list == listChanges {
                    placeRow(item.id, at: place)
                }
            }
            // First in a section, its card's head has the mark.
            .landingMark(item.id == tracking.placing && tracking.section == nil)
            // Until an added row has entered it takes no taps, and its frame is where it will be
            // rather than where it is drawn, so VoiceOver and the UI tests find it once it has.
            .accessibilityEntering(item.id == entering)
            .railRow()
            .reportingRailPitch(
                isOn: notesRestingPitch(of: item.id, current: currentID),
            ) { restingContent(item, in: shown) } to: {
                rowFrames.restingPitch[item.id] = $0
            }
            // The whole row, its insets included, as the rail stacks it.
            .reportingFrame(tracking.isOn) { rowFrames.rows[item.id] = $0 }
            .reportingFrame(item.id == tracking.swapped) { rowFrames.swapped = $0 }
            .contentShape(.rect)
            .onTapGesture {
                guard item.id != entering else { return }
                closeHeartRate()
                session.openRowSheet(RowSheet(id: item.id))
            }
            // Outermost, as the system's swipe actions are, or their Remove is folded into the
            // row's accessibility element, where VoiceOver and the UI tests never find it. The
            // row's tap stays on where the swipe is off.
            .swipeToDelete(item.id, isOn: tracking.swipes(item.id, current: currentID)) {
                delete($0)
            }
    }

    /// Row `id`'s own space above its label. None first in a section: the card's edge lands under
    /// the bar, and the section's name is its room.
    private func topSpace(
        of id: WorkoutExercise.ID,
        current: WorkoutExercise.ID?,
    ) -> CGFloat {
        id == current && landingSection(of: id) == nil ? Self.currentTopSpace : 0
    }

    /// The row about to become current: from the mark of the set before it, or from the end of the
    /// rest before it, through its hold. Its swipe goes off then, so left open it closes while the
    /// row is still at rest: closed as the row grew, it came in at full size at once.
    var comingUp: WorkoutExercise.ID? {
        let isMoving = phase.marked != nil && phase.leadsTo.resting == nil
        return isMoving || isRestUp ? live?.currentSet?.row : nil
    }

    /// A row's content: its label, and under it its rest, as part of the row, so the row's own
    /// stretch of rail runs through the room it opens. A rest between sets, drawn inside the
    /// label, reads to VoiceOver as its own element after it (`SlotCount.spoken`).
    func rowContent(
        _ item: WorkoutExercise,
        current: WorkoutExercise.ID?,
        parts: RowParts?,
        canReorder: Bool,
    ) -> some View {
        LabelWithRest(
            label: rowElement(
                rowLabel(item, parts: parts),
                of: item.id,
                superset: parts?.superset ?? "",
                canReorder: canReorder,
            )
            // The row, then its sets and figures, then its rest, as VoiceOver reads them,
            // in a container of their own, so the order holds against the other rows.
            .setTargets()
            .overlay(alignment: .bottom) { parts?.restBetween.map(\.spoken) }
            .overlay(alignment: .bottom) {
                item.id == current ? rideHeartRate(of: item.id, isSpoken: true) : nil
            }
            .accessibilityElement(children: .contain),
            rest: parts?.restAfter ?? .closed,
            restAbove: parts?.restBefore ?? .closed,
            onRestHeight: { rowFrames.restHeights[item.id] = $0 },
        )
    }

    /// A row's label as VoiceOver reads it: a button that opens the row's sheet, with its
    /// `superset` as its value and its moves as actions. On the label alone, not the whole row, so
    /// a rest drawn in the row is its own element and no button.
    func rowElement(
        _ label: some View,
        of id: WorkoutExercise.ID,
        superset: String,
        canReorder: Bool,
    ) -> some View {
        label
            .accessibilityAddTraits(.isButton)
            .accessibilityFocused($focusedRow, equals: id)
            .accessibilityValue(superset)
            // None where it would do nothing: at an end, or with one row. None logs a set, on the
            // current exercise either: the key logs.
            .accessibilityActions {
                if canReorder {
                    if let up = workout.slotMovingUp(id, skippingEmpty: live != nil) {
                        Button("Move up") { step(id, to: up, wentUp: true) }
                    }
                    if let down = workout.slotMovingDown(id, skippingEmpty: live != nil) {
                        Button("Move down") { step(id, to: down, wentUp: false) }
                    }
                    supersetActions(id)
                }
            }
            .accessibilityIdentifier("workout.exercise")
            // Within the row's container, before its sets' buttons, which start inside its frame
            // (`setTargets()`).
            .accessibilitySortPriority(1)
    }

    /// While the list crossfades into or out of a rest between two sets, the current exercise's
    /// caption line as it is now, which both copies of the list draw, so the line changes in
    /// place rather than crossfading two words over each other (`CaptionInPlace`). Only within
    /// one exercise: both copies have it current.
    func captionInPlace(
        in shown: LiveWorkout?,
        current currentID: WorkoutExercise.ID?,
        rows: [WorkoutExercise.ID: RowParts],
    ) -> CaptionInPlace? {
        guard isCrossfading, phase.drawnRest?.isWithinExercise == true,
              let item = shown?.workout.exercises.first(where: { $0.id == currentID }),
              let parts = rows[item.id], let set = parts.set
        else { return nil }
        return CaptionInPlace(
            focus: focus(of: item, on: set, after: parts.after),
            setRest: parts.restBetween,
        )
    }

    /// Each row's bars, rests, and state in the workout, for the rows' closure to hold as values.
    /// Worked out in the closure, the rests read the stored workout live but the phase as the
    /// closure was made: a row redrawn on its own as a log was stored read the set in the workout
    /// with the phase from before the log, which hides it, and the last set's rest line went into
    /// the numbers' room for a pass, the rows below jumping up 24 pt as it came back out.
    /// `drawn` is the workout whose rows the list draws, `shown`'s where one is in progress.
    func rowParts(
        of drawn: Workout,
        in shown: LiveWorkout?,
        current: WorkoutExercise.ID?,
    ) -> [WorkoutExercise.ID: RowParts] {
        let bars = rowBars(in: shown)
        let finished = Set(shown?.finishedRows ?? [])
        let set = shown?.currentSet
        let after = shown.flatMap { shown in set.flatMap { afterText(for: $0, in: shown) } }
        // Resting between two exercises, the next one grows a step once the rest shows, and
        // stays grown through the move out of the rest until it opens: dropped as the rest
        // ended, it shrank back for a frame before growing again.
        let isRestingBetween = phase.drawnRest.map { !$0.isWithinExercise && $0.beat >= .shown }
            ?? (phase.leavingRest?.beat != nil)
        let nextUp = isRestingBetween ? set?.row : nil
        let rest = drawnRestBlock()
        let doneOnce = shown?.doneOnce ?? drawn.doneOnce
        return drawn.exercises.reduce(into: [:]) { parts, item in
            parts[item.id] = RowParts(
                bars: bars[item.id],
                restBetween: setWait(of: item.id, current: current),
                restAfter: rest?.block(in: item.id, above: false) ?? .closed,
                restBefore: rest?.block(in: item.id, above: true) ?? .closed,
                isDone: finished.contains(item.id),
                isNextUp: item.id == nextUp,
                set: item.id == current ? set : nil,
                after: item.id == current ? after : nil,
                superset: drawn.supersetText(of: item.id, doneOnce: doneOnce) ?? "",
            )
        }
    }

    /// The current exercise's content as it will rest once its set in progress has moved the
    /// workout off it, with no rest open around it: its bars one set on, or, with that set its
    /// last, done and with none. What a move off it lands by, as it shrinks to this
    /// (`reportingRailPitch(isOn:of:to:)`): at accessibility sizes the bars take a line of their
    /// own.
    func restingContent(_ item: WorkoutExercise, in shown: LiveWorkout?) -> some View {
        let progress = shown?.bars(of: item.id)?.afterSet
        let isDone = progress.map { $0.done >= $0.total } ?? false
        return LabelWithRest(
            label: RowLabel(
                title: item.exercise.name,
                detail: item.detailParts(locale: locale),
                bars: isDone ? nil : progress.map(setProgress),
                isDone: isDone,
            ),
            rest: .closed,
        )
    }

    /// Whether `id`'s row measures its pitch at rest from a hidden copy of it
    /// (`restingContent(_:in:)`): the current exercise, while it stands grown. Measured, not noted
    /// from the row before it grew, since a screen made with the workout under way, as the app
    /// reopening into one and Start on a workout opened from Workouts both make, never saw that
    /// row at rest: with no pitch, a move off it landed the next row as the shift ended, in a
    /// second motion. Not while Start grows it or a move is under way, when nothing reads it and
    /// the copy would only be laid out again on every frame.
    func notesRestingPitch(of id: WorkoutExercise.ID, current: WorkoutExercise.ID?) -> Bool {
        id == current && !isStarting && !isMovingOn
    }

    /// Scrolls the current exercise's row up to just under the bar.
    func scrollToCurrent() {
        if let place = currentPlace {
            scrollPosition.scrollTo(y: place.landingY)
        }
    }
}

/// Which rows report where they are, and which swipe, as `screen` read it for the pass. A value, so
/// the rows'
/// closure holds it: read in the closure, which runs again as the stored log changes, it read
/// the log ahead of the screen's phase, and the next exercise reported its place for a pass
/// between two where the row left did, which SwiftUI logged as a geometry action cycling.
struct RowTracking {
    /// The list the rows are in (`WorkoutScreen.listChanges`).
    let list: Int
    /// Every row reports its frame: in a workout, and from Start's press.
    let isOn: Bool
    /// The row that reports its place (`WorkoutScreen.growingID(in:current:)`), while `isOn`.
    let placing: WorkoutExercise.ID?
    /// The section whose card that row lands by (`WorkoutScreen.landingSection(of:)`).
    let section: WorkoutSection.ID?
    /// The row about to become current (`WorkoutScreen.comingUp`).
    let comingUp: WorkoutExercise.ID?
    /// The row swapped and not yet drawn so, whose frame the scroll to it reads (`SwapHold`).
    let swapped: WorkoutExercise.ID?
    /// The workout's parts, which say what may be moved; nil with none in progress.
    private let parts: WorkoutParts?

    init(
        list: Int,
        isOn: Bool,
        growing: WorkoutExercise.ID?,
        in section: WorkoutSection.ID?,
        comingUp: WorkoutExercise.ID?,
        swapped: WorkoutExercise.ID?,
        parts: WorkoutParts?,
    ) {
        self.list = list
        self.isOn = isOn
        placing = isOn ? growing : nil
        self.section = isOn ? section : nil
        self.comingUp = comingUp
        self.swapped = swapped
        self.parts = parts
    }

    /// Whether the rows shown are the workout's own, which a move or a superset drawn on them
    /// changes: not while an exercise shows in parts.
    var canReorder: Bool {
        parts?.isSplit != true
    }

    /// Whether row `id` swipes to its Remove: not the current one, nor the one about to be, nor a
    /// part done before a swap.
    func swipes(_ id: WorkoutExercise.ID, current: WorkoutExercise.ID?) -> Bool {
        id != current && id != comingUp && parts?.isOpen(id) != false
    }
}
