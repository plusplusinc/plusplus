import DesignSystem
import SwiftUI
import WorkoutStore

/// One of a workout row's planned numbers in a sheet, as a `ValueRow`: its label, its value, its
/// − and + keys within the plan's limits, and, for a weight, a timed set's time, a distance, or a
/// rest, a ruler. The exercise sheet shows one per part of the row's plan; a set's own sheet, its
/// target and its weight, over a copy of the row at the set's numbers. While a ruler shows, its
/// value keeps one shape, a weight, miles, or kilometers one decimal and a time or rest both its
/// units ("0m 45s"), so its parts don't come and go as it turns; the shape changes in the open's
/// own transaction, so the value's numeric transition slides it in and out with the row.
struct PlanValueRow<Accessory: View, Footer: View>: View {
    @Binding var item: WorkoutExercise
    let part: PlanPart
    /// In place of the part's own label, as a superset's "Rounds".
    var label: String?
    var note: String?
    var tag: String?
    var showsTag = true
    /// In place of the part's own spoken value, as a superset's bare round count.
    var spokenValue: String?
    let isOpen: Bool
    let onToggle: () -> Void
    /// Told as a ruler starts moving, as the finger lifts, and as it comes to rest.
    var onRulerMotion: (RulerMotion) -> Void = { _ in }
    /// What it takes to give each set its own number; nil for one set's numbers.
    var bySet: BySet?
    var accessory: Accessory?
    var footer: Footer?

    /// How a row offers Constant and Variable (`SetSteps`).
    struct BySet {
        /// What a set is called: "Set", or "Round" in a superset of more than one.
        let word: String
        /// Makes the change it is handed, the part turning Constant or Variable, in the motion
        /// its sheet grows in.
        let onVary: (() -> Void) -> Void
    }

    @Environment(\.locale) private var locale

    var body: some View {
        // Read once: a set's sheet works its row out on each read of the binding.
        let row = item
        let isVariable = row.isVariable(part)
        let ruler = row.ruler(of: part, locale: locale) { item.set(part, to: $0) }
        ValueRow(
            label: label ?? row.label(of: part),
            note: note,
            value: value(of: row, dialed: isOpen && ruler != nil),
            number: row.amount(of: part),
            tag: tag,
            showsTag: showsTag,
            spokenValue: spokenValue ?? row.spokenValue(of: part, locale: locale),
            isOpen: isOpen,
            canDecrease: !isVariable && row.canStep(part, by: .down),
            canIncrease: !isVariable && row.canStep(part, by: .up),
            onToggle: onToggle,
            onStep: { item.step(part, by: StepDirection($0)) },
            ruler: ruler?.onMotionChange(onRulerMotion),
            sets: row.canVary(part) ? bySet.map { setSteps(row, $0) } : nil,
            accessory: accessory,
            footer: footer,
        )
    }

    /// Its sets' lines, each at its own number, stepped alone; while the part is Constant, every
    /// one at the plan's, and stepping it.
    private func setSteps(_ row: WorkoutExercise, _ bySet: BySet) -> SetSteps {
        let isVariable = row.isVariable(part)
        return SetSteps(
            label: row.label(of: part),
            isTime: part == .target && row.plan.target.isTime,
            isVariable: Binding { isVariable } set: { isOn in
                bySet.onVary { item.setVariable(isOn, part) }
            },
            lines: row.rounds.map { round in
                let set = row.at(round: round)
                return SetSteps.Line(
                    id: round,
                    name: "\(bySet.word) \(round.formatted(.number.locale(locale)))",
                    value: row.lineValue(of: part, round: round, dialed: true, locale: locale),
                    number: set.amount(of: part),
                    spokenValue: set.spokenValue(of: part, locale: locale),
                    canDecrease: set.canStep(part, by: .down),
                    canIncrease: set.canStep(part, by: .up),
                    ruler: set.ruler(of: part, locale: locale) { amount in
                        if isVariable {
                            item.set(part, round: round, to: amount)
                        } else {
                            item.set(part, to: amount)
                        }
                    }?
                        .onMotionChange(onRulerMotion),
                )
            },
            onStep: { round, key in
                if isVariable {
                    item.step(part, round: round, by: StepDirection(key))
                } else {
                    item.step(part, by: StepDirection(key))
                }
            },
        )
    }

    /// A time or a rest in its parts, anything else as text; `dialed`, in its ruler's shape.
    private func value(of row: WorkoutExercise, dialed: Bool) -> RowValue {
        if let time = row.timeParts(of: part, dialed: dialed, locale: locale) {
            return RowValue(time)
        }
        return RowValue(
            dialed ? row.dialedValue(of: part, locale: locale)
                : row.value(of: part, locale: locale),
        )
    }
}

extension PlanValueRow where Accessory == EmptyView, Footer == EmptyView {
    /// A row with no accessory and no footer.
    init(
        item: Binding<WorkoutExercise>,
        part: PlanPart,
        label: String? = nil,
        note: String? = nil,
        spokenValue: String? = nil,
        isOpen: Bool,
        onToggle: @escaping () -> Void,
        onRulerMotion: @escaping (RulerMotion) -> Void = { _ in },
        bySet: BySet? = nil,
    ) {
        self.init(
            item: item,
            part: part,
            label: label,
            note: note,
            spokenValue: spokenValue,
            isOpen: isOpen,
            onToggle: onToggle,
            onRulerMotion: onRulerMotion,
            bySet: bySet,
            accessory: nil,
            footer: nil,
        )
    }
}

extension WorkoutExercise {
    /// Its weight, a timed set's time, a distance, or a rest, dragged on a ruler; `set` takes each
    /// value it passes. Nil for a part with none.
    func ruler(
        of part: PlanPart,
        locale: Locale,
        set: @escaping (Double) -> Void,
    ) -> ValueRuler? {
        switch part {
        case .weight:
            weightRange.map { range in
                ValueRuler(
                    value: amount(of: .weight),
                    range: range,
                    label: {
                        $0.formatted(.number.precision(.fractionLength(0 ... 1)).locale(locale))
                    },
                    onChange: set,
                )
            }
        case .target:
            switch shownTarget {
            case .reps:
                nil
            case let .time(seconds):
                .time(seconds, range: Self.timeRange, locale: locale) { set(Double($0)) }
            case let .distance(distance):
                .distance(distance.amount, in: distance.unit, locale: locale, set: set)
            }
        case .rest:
            .time(rest, range: Self.restRange, locale: locale) { set(Double($0)) }
        case .sets:
            nil
        }
    }
}

extension RowValue {
    /// A time as the store wrote it, its parts handed to the row as they are.
    init(_ time: TimeParts) {
        self = .time(
            time.units.map { TimePiece(id: $0.id, number: $0.number, unit: $0.unit) },
            words: time.words,
        )
    }
}

extension StepDirection {
    /// The way a `ValueRow`'s key steps a part: + up, − down.
    init(_ key: StepKey) {
        self = key == .increase ? .up : .down
    }
}

extension ValueRuler {
    /// Wide enough to drag a 5 s tick, a minute, or a tenth of a mile, at a time.
    private static var timeSpacing: CGFloat {
        10
    }

    /// A ruler in minutes, a reminder's: a tick each minute, taller each five, where its − / +
    /// go, and tallest, labeled, each ten.
    static func minutes(
        _ minutes: Int,
        range: ClosedRange<Int>,
        set: @escaping (Int) -> Void,
    ) -> ValueRuler {
        ValueRuler(
            value: Double(minutes),
            range: Double(range.lowerBound) ... Double(range.upperBound),
            tick: 1,
            medium: 5,
            major: 10,
            spacing: timeSpacing,
            onChange: { set(Int($0.rounded())) },
        )
    }

    /// A ruler in seconds, a timed set's or a rest's: a tick each 5 s, so a drag can rest on any
    /// 5 s (a rest's − / + still go to its 15 s marks), taller each 15 s and
    /// tallest each 30 s, labeled at 30 s and each whole minute: "17m 30s" between "17m" and
    /// "18m" ran into both.
    static func time(
        _ seconds: Int,
        range: ClosedRange<Int>,
        locale: Locale,
        set: @escaping (Int) -> Void,
    ) -> ValueRuler {
        ValueRuler(
            value: Double(seconds),
            range: Double(range.lowerBound) ... Double(range.upperBound),
            tick: Double(WorkoutExercise.timeStep),
            medium: 15,
            major: 30,
            spacing: timeSpacing,
            label: { WorkoutExercise.rulerTime(Int($0), locale: locale) },
            onChange: { set(Int($0.rounded())) },
        )
    }

    /// A ruler in a distance's unit: a tick each of its steps, taller each five and tallest,
    /// labeled, each ten, so whole miles and kilometers, or each 500 m.
    static func distance(
        _ amount: Double,
        in unit: DistanceUnit,
        locale: Locale,
        set: @escaping (Double) -> Void,
    ) -> ValueRuler {
        ValueRuler(
            value: amount,
            range: unit.range,
            tick: unit.step,
            medium: unit.step * 5,
            major: unit.step * 10,
            spacing: timeSpacing,
            label: { $0.formatted(.number.precision(.fractionLength(0)).locale(locale)) },
            onChange: set,
        )
    }
}
