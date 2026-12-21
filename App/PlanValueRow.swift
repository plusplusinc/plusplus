import DesignSystem
import SwiftUI
import WorkoutStore

/// One of a workout row's planned numbers in a sheet, as a `ValueRow`: its label, its value, its
/// − and + keys within the plan's limits, and, for a weight, a timed set's time, or a rest, a
/// ruler. The exercise sheet shows one per part of the row's plan; a set's own sheet, its reps or
/// time and its weight, over a copy of the row at the set's numbers. While a ruler shows, its
/// value keeps one shape, a weight one decimal and a time or rest both its units ("0m 45s"), so
/// its parts don't come and go as it turns; the shape changes in the open's own transaction, so
/// the value's numeric transition slides it in and out with the row.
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
    var accessory: Accessory?
    var footer: Footer?

    @Environment(\.locale) private var locale

    var body: some View {
        // Read once: a set's sheet works its row out on each read of the binding.
        let row = item
        let ruler = ruler(row)
        ValueRow(
            label: label ?? row.label(of: part),
            note: note,
            value: value(of: row, dialed: isOpen && ruler != nil),
            number: row.amount(of: part),
            tag: tag,
            showsTag: showsTag,
            spokenValue: spokenValue ?? row.spokenValue(of: part, locale: locale),
            isOpen: isOpen,
            canDecrease: row.canStep(part, by: .down),
            canIncrease: row.canStep(part, by: .up),
            onToggle: onToggle,
            onStep: { item.step(part, by: StepDirection($0)) },
            ruler: ruler?.onMotionChange(onRulerMotion),
            accessory: accessory,
            footer: footer,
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

    /// The weight, a timed set's time, or a rest, dragged on a ruler in its open row.
    private func ruler(_ row: WorkoutExercise) -> ValueRuler? {
        switch part {
        case .weight:
            guard let amount = row.plan.weight?.amount, let range = row.weightRange
            else { return nil }
            let locale = locale
            return ValueRuler(
                value: amount,
                range: range,
                label: { $0.formatted(.number.precision(.fractionLength(0 ... 1)).locale(locale)) },
                onChange: { item.setWeight($0) },
            )
        case .target:
            guard case let .time(seconds) = row.plan.target else { return nil }
            return .time(seconds, range: WorkoutExercise.timeRange, locale: locale) {
                item.setTime($0)
            }
        case .rest:
            return .time(row.rest, range: WorkoutExercise.restRange, locale: locale) {
                item.setRest($0)
            }
        case .sets:
            return nil
        }
    }
}

extension PlanValueRow where Accessory == EmptyView, Footer == EmptyView {
    /// A row with no accessory and no footer.
    init(
        item: Binding<WorkoutExercise>,
        part: PlanPart,
        isOpen: Bool,
        onToggle: @escaping () -> Void,
        onRulerMotion: @escaping (RulerMotion) -> Void = { _ in },
    ) {
        self.init(
            item: item,
            part: part,
            isOpen: isOpen,
            onToggle: onToggle,
            onRulerMotion: onRulerMotion,
            accessory: nil,
            footer: nil,
        )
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
    /// Room for a "10:00" label each 30 s, six 5 s ticks apart, with a gap between labels.
    private static var timeSpacing: CGFloat {
        10
    }

    /// A ruler in seconds, a timed set's or a rest's: a tick each 5 s, so a drag can rest on any
    /// 5 s (a rest's − / + still go to its 15 s marks), taller each 15 s, labeled each 30 s in
    /// minutes and seconds as the open row reads.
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
}
