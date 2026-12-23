import DesignSystem
import SwiftUI
import WorkoutStore

/// A workout row's values, a `ValueRow` for each part its exercise has, under the exercise's
/// equipment and its note (`NoteCard`). A tap on the note opens it for writing in its own sheet
/// over this one (`NoteSheet`), whose checkmark saves it, trimmed, and whose × throws the
/// changes away.
/// A row's stepper opens one at a time. Changes apply as they're made, a ruler's drag at the
/// lift and as it comes to rest, not on every tick. The More menu
/// holds Customize…, which pushes the exercise's Customize form inside the sheet (its back
/// chevron returns to the sheet, the change showing), and Remove. Each opening starts afresh,
/// on the row's values, even one asked for as the last sheet goes down; after Create, the new
/// row's sheet opens with that form already pushed.
struct ExerciseSheet<Customize: View>: View {
    @Binding var item: WorkoutExercise
    /// The names of the equipment the exercise uses, in display order.
    let equipment: [String]
    /// The names of the exercises in a superset with it, which share its round count, or nil.
    let partners: String?
    /// The values it steps, in order (`Workout.sheetParts(of:)`).
    let parts: [SheetPart]
    /// Its superset's rest; nil for a plain row.
    var rounds: RoundSteps?
    /// The exercise's Customize form, pushed inside the sheet.
    @ViewBuilder let customize: () -> Customize
    let onDelete: () -> Void
    /// Told as a ruler starts moving, as the finger lifts, and as it comes to rest, once the
    /// value is written, so the lift saves at once.
    let onRulerMotion: (RulerMotion) -> Void
    /// Whether it opens with Customize already pushed, as after Create.
    var opensCustomizing = false
    /// Saves the note as written, trimmed; told only when it differs from the stored one.
    let onNote: (String) -> Void
    /// Whether it opens with the note being written over it, as a tap on the note does.
    var opensEditingNote = false

    /// The row, and a superset's rest, as a ruler's drag has them, until it rests: written on
    /// every tick, a value redrew the whole workout screen behind the sheet, and the list the
    /// workout was opened from, and the ruler dropped frames.
    @State private var dragged: WorkoutExercise?
    @State private var draggedRoundRest: Int?
    /// A ruler is moving, under the finger or coasting.
    @State private var isDragging = false
    @State private var isCustomizing = false
    /// The note as last saved, shown in place of the stored one until the sheet goes, so the
    /// words never flash back while the save lands.
    @State private var savedNote: String?
    /// `shown` once changed; nil reads as it opened, so the first layout is already final: set
    /// from `onAppear`, the sheet laid out twice in its first frame, an `OnScrollGeometryChange`
    /// fault.
    @State private var changed: Shown?
    @State private var open: SheetPart?
    /// The height the sheet grew to, to fit a row as it opened; a detent from then on, so the
    /// sheet stays there while it's open.
    @State private var fitted: CGFloat?
    /// A row is opening below the large height: the sheet grows to fit once its content has the
    /// row's open height, or not at all once the row has opened, so a later change in height
    /// (a footer's, a value's) never grows it.
    @State private var growsToFit = false
    /// The sheet's height inside its safe area, which a `.height` detent measures.
    @State private var sheetHeight: CGFloat = 0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroller in
                ScrollView {
                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        if !equipment.isEmpty {
                            Tags(equipment)
                                .padding(.bottom, Spacing.xs)
                        }
                        // A card in the rows' stack, as far from the first as they are apart.
                        NoteCard(text: note) {
                            open = nil
                            isWritingNote = true
                        }
                        ForEach(parts, id: \.self) { part in
                            row(part) { toggle(part, scroller) }
                                .id(part)
                        }
                    }
                    .padding(.horizontal, Spacing.md)
                    .padding(.vertical, Spacing.md)
                }
                .onScrollGeometryChange(for: CGFloat.self, of: \.endY) { _, overflow in
                    fit(overflow)
                }
            }
            .background(Color.pp(.background))
            .navigationTitle(item.exercise.name)
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $isCustomizing) {
                customize()
            }
            .toolbar {
                // A long name wraps to a second line, its two lines about the same length,
                // rather than cutting off after a few words. The bar caps its size, as it does
                // the system's title, and a long press shows it large.
                ToolbarItem(placement: .principal) {
                    BalancedText(item.exercise.name, lineLimit: 2)
                        .font(.ppBarTitle)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityShowsLargeContentViewer()
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    moreMenu
                }
            }
        }
        // Search in Customize's Equipment list takes the sheet to full height. Set on the stack,
        // above every pushed screen: set on Customize, it never reached Equipment, which
        // Customize pushes, and the sheet rose only with the keyboard and fell back with it.
        .environment(\.expandSheet) { detent = .large }
        .onAppear(perform: pushCustomizeIfOpening)
        // Swiped down while a ruler coasts: what it showed last is written.
        .onDisappear { rulerMoved(.resting) }
        // Left mid-drag: what the ruler shows is written and saved, as at a lift.
        .onReceive(
            NotificationCenter.default
                .publisher(for: UIApplication.willResignActiveNotification),
        ) { _ in
            if isDragging {
                rulerMoved(.coasting)
            }
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { sheetHeight = $0 }
        .sheet(isPresented: Binding { isWritingNote } set: { isWritingNote = $0 }) {
            NoteSheet(note: note, onSave: save)
        }
        .presentationDetents(detents, selection: Binding { detent } set: { detent = $0 })
        .presentationDragIndicator(.visible)
        .sheetGround()
    }

    /// At the medium height an open ruler sat near the screen's bottom edge, under the thumb's
    /// reach, and the rows under it were cut off. Any row that opens with the sheet below large
    /// grows it by what its content now overflows, in the row's own motion; the system holds a
    /// height past large to large. The content's size is the open row's from the first frame of
    /// its animation, so this lands a layout pass after the tap, not after the row has opened.
    /// In a sheet the scroll view's container already excludes the bar and the home indicator
    /// (measured on iOS 27), so the overflow alone is what the sheet grows by.
    private func fit(_ overflow: CGFloat) {
        guard growsToFit else { return }
        growsToFit = false
        guard overflow > 0, detent != .large else { return }
        let height = sheetHeight + overflow
        fitted = height
        withAnimation(.tapChange) {
            detent = .height(height)
        }
    }

    /// In a superset, sets are rounds, shared with its partners.
    private func isRounds(_ part: SheetPart) -> Bool {
        part == .plan(.sets) && partners != nil
    }

    /// A part's row: the plan's through `PlanValueRow`, a superset's rest after each round its
    /// own, stepped through the workout.
    @ViewBuilder
    private func row(_ part: SheetPart, onToggle: @escaping () -> Void) -> some View {
        let auto = isAuto(part)
        switch part {
        case let .plan(plan):
            PlanValueRow(
                item: held,
                part: plan,
                // Rounds read as the bare count under their label, "Rounds, 3", not "3 sets".
                label: isRounds(part) ? "Rounds" : nil,
                note: note(on: part),
                tag: auto == nil ? nil : "Auto",
                showsTag: auto?.wrappedValue == true,
                spokenValue: isRounds(part) ? item.value(of: plan, locale: locale) : nil,
                isOpen: open == part,
                onToggle: onToggle,
                onRulerMotion: rulerMoved,
                accessory: auto.map(autoSwitch),
                footer: auto.map { restFooter(isAuto: $0.wrappedValue, of: part) },
            )
        case .restAfterRound:
            let isOpen = open == part
            ValueRow(
                label: "Rest",
                note: note(on: part),
                // While its ruler shows, both its units, as `PlanValueRow` says.
                value: rounds.map { _ in
                    RowValue(WorkoutExercise.restParts(
                        Int(number(of: part)),
                        dialed: isOpen,
                        locale: locale,
                    ))
                } ?? "",
                number: number(of: part),
                tag: auto == nil ? nil : "Auto",
                showsTag: auto?.wrappedValue == true,
                spokenValue: rounds?.spoken() ?? "",
                isOpen: isOpen,
                canDecrease: rounds?.canStep(.down) ?? false,
                canIncrease: rounds?.canStep(.up) ?? false,
                onToggle: onToggle,
                onStep: { rounds?.step(StepDirection($0)) },
                ruler: rounds.map { rounds in
                    ValueRuler.time(
                        Int(number(of: part)),
                        range: WorkoutExercise.restRange,
                        locale: locale,
                        set: { seconds in
                            if isDragging {
                                draggedRoundRest = seconds
                            } else {
                                rounds.set(seconds)
                            }
                        },
                    )
                    .onMotionChange(rulerMoved)
                },
                accessory: auto.map(autoSwitch),
                footer: auto.map { restFooter(isAuto: $0.wrappedValue, of: part) },
            )
        }
    }

    private func number(of part: SheetPart) -> Double {
        switch part {
        case let .plan(plan): held.wrappedValue.amount(of: plan)
        case .restAfterRound: draggedRoundRest.map(Double.init) ?? rounds?.seconds() ?? 0
        }
    }

    /// Whether a rest part is automatic, as a switch; nil for a part that isn't a rest. The
    /// switch animates the value and its tag as it goes.
    private func isAuto(_ part: SheetPart) -> Binding<Bool>? {
        switch part {
        case .plan(.rest): held.isRestAuto.animation(.quickChange)
        case .restAfterRound: roundsAuto?.animation(.quickChange)
        case .plan: nil
        }
    }

    /// Off from a drag's first tick, as a rest set by hand is.
    private var roundsAuto: Binding<Bool>? {
        rounds.map { rounds in
            Binding {
                draggedRoundRest == nil && rounds.isAuto.wrappedValue
            } set: { isAuto in
                draggedRoundRest = nil
                rounds.isAuto.wrappedValue = isAuto
            }
        }
    }

    /// The row as shown: a ruler's drag lands in the sheet until it lifts, a step in the workout
    /// at once.
    private var held: Binding<WorkoutExercise> {
        Binding {
            dragged ?? item
        } set: { changed in
            if isDragging {
                dragged = changed
            } else {
                item = changed
            }
        }
    }

    /// Writes what a drag has shown as it lifts and as the ruler rests, then tells `onRulerMotion`.
    private func rulerMoved(_ motion: RulerMotion) {
        isDragging = motion != .resting
        if motion != .dragging {
            writeDragged()
        }
        if motion == .resting {
            dragged = nil
            draggedRoundRest = nil
        }
        onRulerMotion(motion)
    }

    /// Only the plan, which is all a ruler changes: the row's exercise may have been stored anew
    /// under the drag, its note or its settings.
    private func writeDragged() {
        if let dragged, dragged.plan != item.plan {
            item.plan = dragged.plan
        }
        if let draggedRoundRest, let rounds,
           rounds.isAuto.wrappedValue || Int(rounds.seconds()) != draggedRoundRest
        {
            rounds.set(draggedRoundRest)
        }
    }

    /// Inside an open rest, under its keys.
    private func autoSwitch(_ isOn: Binding<Bool>) -> some View {
        Toggle("Auto", isOn: isOn)
            .font(.ppRowTitle)
            .foregroundStyle(.pp(.textPrimary))
            // The switch draws its track about 2 pt past its frame's trailing edge (measured on
            // iOS 27); this keeps the track itself as far from the row's edge as the label is.
            .padding(.trailing, Spacing.xxs)
    }

    /// Under an open rest: what automatic rest follows while it's on, and that a rest set by
    /// hand stays put while it's off. Both are laid out, the other one clear, so the footer keeps
    /// the taller one's height: the first step, which turns Auto off, moves nothing. Otherwise the
    /// sheet, scrolled to the open row, kept its end in view by sliding the row's keys from under
    /// the finger, and a second tap landed on the row and closed it.
    private func restFooter(isAuto: Bool, of part: SheetPart) -> some View {
        let change = rounds?.change ?? [item].restChange
        // A sentence, so its time reads condensed ("1 min 35 sec"), open or closed.
        let seconds = Int(number(of: part))
        let time = WorkoutExercise.restInSentence(seconds, locale: locale)
        let spokenTime = WorkoutExercise.restInSentence(seconds, spoken: true, locale: locale)
        let held = "Stays at \(time) when you change \(change)."
        let spokenHeld = "Stays at \(spokenTime) when you change \(change)."
        return SwapKeepingHeight(showsFirst: isAuto) {
            Text(explanation)
        } second: {
            Text(held).accessibilityLabel(spokenHeld)
        }
    }

    /// What automatic rest follows.
    private var explanation: String {
        if rounds != nil {
            return "Auto rest follows the exercises in this superset."
        }
        if case .time = item.plan.target {
            return "Auto rest matches the set's time."
        }
        return "Auto rest follows your reps and the exercise. Heavier sets rest longer."
    }

    /// What a part is for, in gray under its label, where the label alone doesn't say.
    private func note(on part: SheetPart) -> String? {
        switch part {
        case .plan(.sets): partners.map { "Shared with \($0)" }
        case .plan(.rest): "After each set"
        case .plan(.target), .plan(.weight): nil
        case .restAfterRound:
            "After each round" + (partners.map { ", shared with \($0)" } ?? "")
        }
    }

    /// Opens or closes a part's stepper. Once one has opened, the sheet scrolls only as far as
    /// it takes to show the whole row, its keys below its edge included, so a row in view stays
    /// put.
    private func toggle(_ part: SheetPart, _ scroller: ScrollViewProxy) {
        let opening = open != part
        growsToFit = opening && detent != .large
        withAnimation(.tapChange) {
            open = opening ? part : nil
        } completion: {
            growsToFit = false
            guard opening, open == part else { return }
            withAnimation(.tapChange) {
                scroller.scrollTo(part)
            }
        }
    }
}

extension ExerciseSheet {
    /// Whether the note is being written, and the sheet's height.
    private struct Shown {
        var isWritingNote: Bool
        var detent: PresentationDetent
    }

    /// As changed, else as it opened: after a tap on the note, with the note being written.
    private var shown: Shown {
        changed ?? Shown(
            isWritingNote: opensEditingNote,
            detent: .medium,
        )
    }

    /// Whether the note's sheet shows over this one.
    private var isWritingNote: Bool {
        get { shown.isWritingNote }
        nonmutating set {
            var shown = shown
            shown.isWritingNote = newValue
            changed = shown
        }
    }

    private var detent: PresentationDetent {
        get { shown.detent }
        nonmutating set {
            var shown = shown
            shown.detent = newValue
            changed = shown
        }
    }

    private var detents: Set<PresentationDetent> {
        var detents: Set<PresentationDetent> = [.medium, .large]
        if let fitted {
            detents.insert(.height(fitted))
        }
        return detents
    }

    private var moreMenu: some View {
        Menu("More", systemImage: "ellipsis") {
            Button("Customize…", systemImage: "slider.horizontal.3") {
                isCustomizing = true
            }
            Button("Remove", systemImage: "minus.circle", role: .destructive) {
                dismiss()
                onDelete()
            }
        }
        .accessibilityIdentifier("exerciseSheet.more")
    }

    /// The note as last saved here, else the stored one.
    private var note: String {
        savedNote ?? item.exercise.note
    }

    /// Saves the note, trimmed, if it differs from the one shown.
    private func save(_ draft: String) {
        let trimmed = draft.trimmedNote
        guard trimmed != note else { return }
        savedNote = trimmed
        onNote(trimmed)
    }

    /// After Create, Customize is pushed before the sheet's first frame, so the sheet rises on
    /// it with no push to see.
    private func pushCustomizeIfOpening() {
        guard opensCustomizing else { return }
        withTransaction(\.disablesAnimations, true) {
            isCustomizing = true
        }
    }
}
