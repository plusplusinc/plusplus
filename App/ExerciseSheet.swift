import DesignSystem
import SwiftUI
import WorkoutStore

/// A superset's rest after each round, read and stepped through the workout, since every member
/// holds it.
struct RoundSteps {
    let value: () -> (text: String, spoken: String)
    /// The rest in seconds, which its digits roll up or down by.
    let seconds: () -> Double
    let canStep: (StepDirection) -> Bool
    let step: (StepDirection) -> Void
    /// Sets it by hand to a number of seconds, as its ruler is dragged; Auto goes off.
    let set: (Int) -> Void
    /// Whether its rest is derived from the members, and a switch to set that.
    let isAuto: Binding<Bool>
    /// What a rest set by hand stays put through, by the members' sets: "reps", "the time", or
    /// "reps or time".
    let change: String
}

/// A workout row's values, a `ValueRow` for each part its exercise has, under the exercise's
/// equipment and its note (`NoteField`). Writing the note raises the sheet to full height,
/// and closes an open value row; the note saves as the writing ends, with nothing to confirm: by
/// Return, a drag on the sheet's content, the close button, a tap on a value row, or the sheet
/// going.
/// A row's stepper opens one at a time. Changes apply as they're made. The More menu
/// holds Customize…, which pushes the exercise's Customize form inside the sheet (its back
/// chevron returns to the sheet, the change showing), and Remove. Each opening starts afresh,
/// on the row's values, even one asked for as the last sheet goes down; after Create, the new
/// row's sheet opens with that form already pushed.
struct ExerciseSheet<Customize: View>: View {
    @Binding var item: WorkoutExercise
    /// The names of the exercises in a superset with it, which share its round count, or nil.
    let partners: String?
    /// The values it steps, in order (`Workout.sheetParts(of:)`).
    let parts: [SheetPart]
    /// Its superset's rest; nil for a plain row.
    var rounds: RoundSteps?
    /// The exercise's Customize form, pushed inside the sheet.
    @ViewBuilder let customize: () -> Customize
    let onDelete: () -> Void
    /// Told as a ruler starts moving, as the finger lifts, and as it comes to rest, so its drag
    /// saves on a beat rather than each tick.
    let onRulerMotion: (RulerMotion) -> Void
    /// Whether it opens with Customize already pushed, as after Create.
    var opensCustomizing = false
    /// Saves the note as written, trimmed; told only when it differs from the stored one.
    let onNote: (String) -> Void
    /// Whether it opens at full height with the note being written, as a tap on the note does.
    var opensEditingNote = false

    @State private var isCustomizing = false
    /// The note as written, shown in place of the stored one from the first keystroke until the
    /// sheet goes, so the words never flash back while the save lands.
    @State private var noteDraft: String?
    /// The note last sent to `onNote`, so ending the writing twice saves once.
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
                        let equipment = [item.exercise].equipment
                        if !equipment.isEmpty {
                            Tags(equipment.map(\.name))
                                .padding(.bottom, Spacing.xs)
                        }
                        // A card in the rows' stack, as far from the first as they are apart.
                        NoteField(text: noteText, isFocused: writingNote)
                        ForEach(parts, id: \.self) { part in
                            row(part) { toggle(part, scroller) }
                                .id(part)
                        }
                    }
                    .padding(.horizontal, Spacing.md)
                    .padding(.vertical, Spacing.md)
                }
                .scrollDismissesKeyboard(.interactively)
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
                    Button(role: .close) {
                        endNote()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    moreMenu
                }
            }
        }
        .onAppear(perform: pushCustomizeIfOpening)
        .onDisappear(perform: endNote)
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { sheetHeight = $0 }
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
                item: $item,
                part: plan,
                // Rounds read as the bare count under their label, "Rounds, 3", not "3 sets".
                label: isRounds(part) ? "Rounds" : nil,
                note: note(on: part),
                tag: auto == nil ? nil : "Auto",
                showsTag: auto?.wrappedValue == true,
                spokenValue: isRounds(part) ? item.value(of: plan, locale: locale) : nil,
                isOpen: open == part,
                onToggle: onToggle,
                onRulerMotion: onRulerMotion,
                accessory: auto.map(autoSwitch),
                footer: auto.map { restFooter(isAuto: $0.wrappedValue, of: part) },
            )
        case .restAfterRound:
            let isOpen = open == part
            ValueRow(
                label: "Rest",
                note: note(on: part),
                // While its ruler shows, both its units, as `PlanValueRow` says.
                value: isOpen && rounds != nil
                    ? WorkoutExercise.dialedTime(Int(number(of: part)), locale: locale)
                    : rounds?.value().text ?? "",
                number: number(of: part),
                tag: auto == nil ? nil : "Auto",
                showsTag: auto?.wrappedValue == true,
                spokenValue: rounds?.value().spoken ?? "",
                isOpen: isOpen,
                canDecrease: rounds?.canStep(.down) ?? false,
                canIncrease: rounds?.canStep(.up) ?? false,
                onToggle: onToggle,
                onStep: { rounds?.step(StepDirection($0)) },
                ruler: rounds.map { rounds in
                    ValueRuler.time(
                        Int(rounds.seconds()),
                        range: WorkoutExercise.restRange,
                        locale: locale,
                        set: rounds.set,
                    )
                    .onMotionChange(onRulerMotion)
                },
                accessory: auto.map(autoSwitch),
                footer: auto.map { restFooter(isAuto: $0.wrappedValue, of: part) },
            )
        }
    }

    private func number(of part: SheetPart) -> Double {
        switch part {
        case let .plan(plan): item.amount(of: plan)
        case .restAfterRound: rounds?.seconds() ?? 0
        }
    }

    /// Whether a rest part is automatic, as a switch; nil for a part that isn't a rest. The
    /// switch animates the value and its tag as it goes.
    private func isAuto(_ part: SheetPart) -> Binding<Bool>? {
        switch part {
        case .plan(.rest): $item.isRestAuto.animation(.quickChange)
        case .restAfterRound: rounds?.isAuto.animation(.quickChange)
        case .plan: nil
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
        endNote()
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

    /// As changed, else as it opened: after a tap on the note, at full height with the note
    /// being written.
    private var shown: Shown {
        changed ?? Shown(
            isWritingNote: opensEditingNote,
            detent: opensEditingNote ? .large : .medium,
        )
    }

    /// The note's field is the title's UIKit text view, which follows a binding, not a
    /// `FocusState`.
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
                endNote()
                isCustomizing = true
            }
            Button("Remove", systemImage: "minus.circle", role: .destructive) {
                endNote()
                dismiss()
                onDelete()
            }
        }
        .accessibilityIdentifier("exerciseSheet.more")
    }

    /// The note field's text: the draft while there is one, else the stored note.
    private var noteText: Binding<String> {
        Binding {
            noteDraft ?? item.exercise.note
        } set: {
            noteDraft = $0
        }
    }

    /// Whether the note is being written, started and ended at the write, by a tap, Return, or
    /// a drag on the content alike: an `onChange` can skip a second change in one frame, and a
    /// skipped end would leave the words unsaved until the sheet goes.
    private var writingNote: Binding<Bool> {
        Binding { isWritingNote } set: { $0 ? startNote() : endNote() }
    }

    /// As writing starts: the sheet rises to full height, and an open value row closes.
    private func startNote() {
        withAnimation(.tapChange) {
            isWritingNote = true
            detent = .large
            open = nil
        }
    }

    /// Ends the writing and saves the note, trimmed, if it differs from the one stored or last
    /// saved. Called from every way out, so it may run more than once; it saves once.
    private func endNote() {
        // Animated, as the note's own writes are, so the rows below follow its helper going.
        withAnimation(.tapChange) {
            isWritingNote = false
        }
        guard let draft = noteDraft else { return }
        let note = draft.trimmedNote
        noteDraft = note
        guard note != (savedNote ?? item.exercise.note) else { return }
        savedNote = note
        onNote(note)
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
