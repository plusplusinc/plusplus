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
    /// Saves the workout as `set` would leave it at a flicked ruler's landing.
    let land: (Int) -> Void
    /// Whether its rest is derived from the members, and a switch to set that.
    let isAuto: Binding<Bool>
    /// What a rest set by hand stays put through, by the members' sets: "reps", "the time", or
    /// "reps or time".
    let change: String
}

/// A workout row's values, a `ValueRow` for each part its exercise has, under the exercise's
/// equipment. A row's stepper opens one at a time. Changes apply as they're made. The More menu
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
    /// Told as a finger takes a ruler and as the ruler comes to rest, which holds its saves.
    let onRulerMoving: (Bool) -> Void
    /// Saves the row as a flicked ruler will leave it once it lands.
    let onRowLanding: (WorkoutExercise) -> Void
    /// Whether it opens with Customize already pushed, as after Create.
    var opensCustomizing = false

    @State private var isCustomizing = false
    @State private var open: SheetPart?
    @State private var detent = PresentationDetent.medium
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
                                .padding(.bottom, Spacing.sm)
                        }
                        ForEach(parts, id: \.self) { part in
                            let auto = isAuto(part)
                            ValueRow(
                                label: label(of: part),
                                note: note(on: part),
                                value: value(of: part),
                                number: number(of: part),
                                tag: auto == nil ? nil : "Auto",
                                showsTag: auto?.wrappedValue == true,
                                spokenValue: spokenValue(of: part),
                                isOpen: open == part,
                                canDecrease: canStep(part, by: .down),
                                canIncrease: canStep(part, by: .up),
                                onToggle: { toggle(part, scroller) },
                                onStep: { step(part, by: StepDirection($0)) },
                                ruler: ruler(for: part),
                                accessory: auto.map(autoSwitch),
                                footer: auto.map { restFooter(isAuto: $0.wrappedValue, of: part) },
                            )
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
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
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
            }
        }
        .onAppear(perform: pushCustomizeIfOpening)
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { sheetHeight = $0 }
        .presentationDetents(detents, selection: $detent)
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

    private func label(of part: SheetPart) -> String {
        switch part {
        case .plan where isRounds(part): "Rounds"
        case let .plan(plan): item.label(of: plan)
        case .restAfterRound: "Rest"
        }
    }

    /// While a ruler shows, its value keeps one shape, a weight one decimal and a time or rest
    /// both its units ("0m 45s"), so its parts don't come and go as it turns. The shape
    /// changes in the open's own transaction, so the value's numeric transition slides it in and
    /// out with the row.
    private func value(of part: SheetPart) -> String {
        let dialed = open == part && ruler(for: part) != nil
        switch part {
        case let .plan(plan) where dialed: return item.dialedValue(of: plan, locale: locale)
        case let .plan(plan): return item.value(of: plan, locale: locale)
        case .restAfterRound where dialed:
            return WorkoutExercise.dialedTime(Int(rounds?.seconds() ?? 0), locale: locale)
        case .restAfterRound: return rounds?.value().text ?? ""
        }
    }

    private func number(of part: SheetPart) -> Double {
        switch part {
        case let .plan(plan): item.amount(of: plan)
        case .restAfterRound: rounds?.seconds() ?? 0
        }
    }

    /// Rounds read as the bare count under their label, "Rounds, 3", not "3 sets".
    private func spokenValue(of part: SheetPart) -> String {
        switch part {
        case let .plan(plan) where isRounds(part): item.value(of: plan, locale: locale)
        case let .plan(plan): item.spokenValue(of: plan, locale: locale)
        case .restAfterRound: rounds?.value().spoken ?? ""
        }
    }

    private func canStep(_ part: SheetPart, by direction: StepDirection) -> Bool {
        switch part {
        case let .plan(plan): item.canStep(plan, by: direction)
        case .restAfterRound: rounds?.canStep(direction) ?? false
        }
    }

    private func step(_ part: SheetPart, by direction: StepDirection) {
        switch part {
        case let .plan(plan): item.step(plan, by: direction)
        case .restAfterRound: rounds?.step(direction)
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
        return ZStack(alignment: .topLeading) {
            Text(explanation)
                .opacity(isAuto ? 1 : 0)
                .accessibilityHidden(!isAuto)
            Text(held)
                .opacity(isAuto ? 0 : 1)
                .accessibilityLabel(spokenHeld)
                .accessibilityHidden(isAuto)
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
    private var detents: Set<PresentationDetent> {
        var detents: Set<PresentationDetent> = [.medium, .large]
        if let fitted {
            detents.insert(.height(fitted))
        }
        return detents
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

/// The rulers.
extension ExerciseSheet {
    /// The weight, a timed set's time, or a rest, dragged on a ruler in its open row.
    private func ruler(for part: SheetPart) -> ValueRuler? {
        switch part {
        case .plan(.weight):
            guard let amount = item.plan.weight?.amount,
                  let range = item.weightRange
            else { return nil }
            let locale = locale
            return ValueRuler(
                value: amount,
                range: range,
                label: { $0.formatted(.number.precision(.fractionLength(0 ... 1)).locale(locale)) },
                onChange: { item.setWeight($0) },
            )
            .onMotion(motion { weight in landing { $0.setWeight(weight) } })
        case .plan(.target):
            guard case let .time(seconds) = item.plan.target else { return nil }
            return timeRuler(seconds, range: WorkoutExercise.timeRange) { item.setTime($0) }
                .onMotion(motion { time in landing { $0.setTime(Int(time.rounded())) } })
        case .plan(.rest):
            return timeRuler(item.rest, range: WorkoutExercise.restRange) { item.setRest($0) }
                .onMotion(motion { rest in landing { $0.setRest(Int(rest.rounded())) } })
        case .restAfterRound:
            return rounds.map { rounds in
                timeRuler(Int(rounds.seconds()), range: WorkoutExercise.restRange, set: rounds.set)
                    .onMotion(motion { rounds.land(Int($0.rounded())) })
            }
        case .plan(.sets):
            return nil
        }
    }

    /// What a ruler's motion does: holds its saves while a finger moves it, and as the finger
    /// lifts on a flick, saves the value it will land on (`landing`), so a value let go of is
    /// in the store before the coast ends.
    private func motion(landing: @escaping (Double) -> Void) -> (RulerMotion) -> Void {
        let moving = onRulerMoving
        return { motion in
            switch motion {
            case .dragging: moving(true)
            case let .coasting(value): landing(value)
            case .resting: moving(false)
            }
        }
    }

    /// Saves the row as `change` leaves it, at the value a flicked ruler will land on.
    private func landing(_ change: (inout WorkoutExercise) -> Void) {
        var row = item
        change(&row)
        onRowLanding(row)
    }

    /// Room for a "10:00" label each 30 s, six 5 s ticks apart, with a gap between labels.
    private static var timeSpacing: CGFloat {
        10
    }

    /// A ruler in seconds, a timed set's or a rest's: a tick each 5 s, so a drag can rest on any
    /// 5 s (a rest's − / + still go to its 15 s marks), taller each 15 s, labeled each 30 s in
    /// minutes and seconds as the open row reads.
    private func timeRuler(
        _ seconds: Int,
        range: ClosedRange<Int>,
        set: @escaping (Int) -> Void,
    ) -> ValueRuler {
        let locale = locale
        return ValueRuler(
            value: Double(seconds),
            range: Double(range.lowerBound) ... Double(range.upperBound),
            tick: Double(WorkoutExercise.timeStep),
            medium: 15,
            major: 30,
            spacing: Self.timeSpacing,
            label: { WorkoutExercise.rulerTime(Int($0), locale: locale) },
            onChange: { set(Int($0.rounded())) },
        )
    }
}

extension StepDirection {
    /// The way a `ValueRow`'s key steps a part: + up, − down.
    fileprivate init(_ key: StepKey) {
        self = key == .increase ? .up : .down
    }
}
