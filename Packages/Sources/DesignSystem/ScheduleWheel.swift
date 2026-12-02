import SwiftUI

/// Routine's schedule under the order card: the system's wheel (`UIPickerView`), with its own
/// momentum, snap, ticks, cylinder, and selection band, cut to `visibleRows` rows so at most one
/// row's room is empty at either end. Its rows, top to bottom: the last workouts done, then a
/// row a day you train from today on, the list ending where it is given; each end simply stops,
/// its row resting in the middle. A row is two lines tall (`rowHeight`, set on the wheel, which
/// SwiftUI's `Picker` can't): on the left the date in SF Mono, the weekday over the month and
/// day, in a column as wide as the widest date given; on the right the workout's name, up to two
/// lines, cut at its tail only where it can't fit. A done row's date is `done`, Log's purple for
/// a day done, its name gray; today's date is green; the rest gray dates and bright names. Each
/// row fills the wheel's width, inset `Spacing.md` at both sides, so the columns keep still as
/// the rows turn. The text grows no larger than `ScheduleRow.largestSize`. It opens resting on
/// row `resting`, today's or the next day you train. What it rests on changes nothing. New rows
/// load where it rests, unanimated.
///
/// VoiceOver reads it as the system's adjustable picker, "Preview", each row in full: "Done,
/// Monday, November 30, Push", "Today, Tuesday, December 1, Pull".
public struct ScheduleWheel: View, Equatable {
    /// A day on the schedule.
    public nonisolated struct Row: Equatable, Sendable {
        public enum Kind: Equatable, Sendable {
            /// A workout finished, from the log.
            case done
            /// What today has, still to do.
            case today
            case coming
        }

        /// "Wed".
        public let weekday: String
        /// "Dec 2".
        public let monthDay: String
        /// "Wednesday, December 2", as VoiceOver hears it.
        public let spokenDate: String
        public let workout: String
        public let kind: Kind

        public init(
            weekday: String,
            monthDay: String,
            spokenDate: String,
            workout: String,
            kind: Kind,
        ) {
            self.weekday = weekday
            self.monthDay = monthDay
            self.spokenDate = spokenDate
            self.workout = workout
            self.kind = kind
        }

        /// "Done, Monday, November 30, Push".
        var spoken: String {
            let words = "\(spokenDate), \(workout)"
            return switch kind {
            case .done: "Done, \(words)"
            case .today: "Today, \(words)"
            case .coming: words
            }
        }
    }

    private let rows: [Row]
    private let resting: Int
    /// Drawn as its rows in a plain stack, the wheel left out, as a snapshot draws them: the
    /// system's wheel draws flat under a white mask there.
    private let isRowsAlone: Bool

    public init(_ rows: [Row], resting: Int) {
        self.init(rows, resting: resting, isRowsAlone: false)
    }

    init(_ rows: [Row], resting: Int, isRowsAlone: Bool) {
        self.rows = rows
        self.resting = resting
        self.isRowsAlone = isRowsAlone
    }

    public var body: some View {
        // The rows' height and text stop growing together: capped here, above the scaled
        // height, which reads the size from its own view's environment.
        Rows(rows: rows, resting: resting, isRowsAlone: isRowsAlone)
            .dynamicTypeSize(...ScheduleRow.largestSize)
    }
}

/// The wheel's rows, at a height that follows the text size.
private struct Rows: View {
    let rows: [ScheduleWheel.Row]
    let isRowsAlone: Bool

    /// The row in the middle: the one given at first, then where it is turned.
    @State private var resting: Int
    /// The widest date given, measured from a hidden copy of each.
    @State private var dateWidth: CGFloat = 0
    /// Two lines of a workout's name, with room around them.
    @ScaledMetric(relativeTo: .body) private var rowHeight = Self.rowHeight

    /// The rows in sight: the middle one and one either side.
    static let visibleRows = 3
    /// A row's height at the default text size.
    static let rowHeight: CGFloat = 60

    init(rows: [ScheduleWheel.Row], resting: Int, isRowsAlone: Bool) {
        self.rows = rows
        self.isRowsAlone = isRowsAlone
        _resting = State(initialValue: min(resting, max(rows.count - 1, 0)))
    }

    var body: some View {
        Group {
            if isRowsAlone {
                VStack(spacing: 0) {
                    ForEach(rows.indices, id: \.self) { index in
                        ScheduleRow(row: rows[index], dateWidth: dateWidth)
                            .frame(height: rowHeight)
                    }
                }
            } else {
                #if os(iOS)
                Wheel(
                    rows: rows,
                    resting: $resting,
                    dateWidth: dateWidth,
                    rowHeight: rowHeight,
                )
                .frame(height: rowHeight * CGFloat(Self.visibleRows))
                .clipped()
                // New rows load unanimated: reloaded inside a Routine row's animated drop,
                // SwiftUI's wheel left the workouts' rows drawn mid-move and overlapping.
                .transaction { $0.animation = nil }
                .onChange(of: rows.count) { resting = min(resting, max(rows.count - 1, 0)) }
                // SwiftUI stands for the hosted wheel in VoiceOver, so it says what it shows.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Preview")
                .accessibilityValue(rows.indices.contains(resting) ? rows[resting].spoken : "")
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: resting = min(resting + 1, rows.count - 1)
                    case .decrement: resting = max(resting - 1, 0)
                    @unknown default: break
                    }
                }
                #endif
            }
        }
        .background { dateMeasure }
    }

    /// Every date line given, hidden, one on another, for the column's width.
    private var dateMeasure: some View {
        ZStack {
            ForEach(Array(Set(rows.flatMap { [$0.weekday, $0.monthDay] })).sorted(), id: \.self) {
                Text($0).font(.ppWorkoutLengthNumber)
            }
        }
        .fixedSize()
        .hidden()
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { dateWidth = $0 }
    }
}

#if os(iOS)
/// The system's wheel with rows of `ScheduleRow`, each hosted on its own.
private struct Wheel: UIViewRepresentable {
    let rows: [ScheduleWheel.Row]
    let resting: Binding<Int>
    let dateWidth: CGFloat
    let rowHeight: CGFloat

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> UIPickerView {
        let picker = UIPickerView()
        context.coordinator.wheel = self
        picker.dataSource = context.coordinator
        picker.delegate = context.coordinator
        picker.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        picker.setContentHuggingPriority(.defaultLow, for: .vertical)
        picker.selectRow(resting.wrappedValue, inComponent: 0, animated: false)
        return picker
    }

    /// The width offered: left to itself, the wheel keeps its own narrower width.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView _: UIPickerView, context _: Context)
        -> CGSize?
    {
        proposal.width.map { CGSize(width: $0, height: proposal.height ?? rowHeight) }
    }

    func updateUIView(_ picker: UIPickerView, context: Context) {
        let old = context.coordinator.wheel
        context.coordinator.wheel = self
        if old.rows != rows || old.dateWidth != dateWidth || old.rowHeight != rowHeight {
            picker.reloadAllComponents()
        }
        // Where it rests, after new rows or a VoiceOver swipe.
        if rows.indices.contains(resting.wrappedValue),
           picker.selectedRow(inComponent: 0) != resting.wrappedValue
        {
            picker.selectRow(resting.wrappedValue, inComponent: 0, animated: old.rows == rows)
        }
    }

    final class Coordinator: NSObject, UIPickerViewDataSource, UIPickerViewDelegate {
        var wheel = Wheel(rows: [], resting: .constant(0), dateWidth: 0, rowHeight: 0)

        func pickerView(_: UIPickerView, didSelectRow row: Int, inComponent _: Int) {
            wheel.resting.wrappedValue = row
        }

        func numberOfComponents(in _: UIPickerView) -> Int {
            1
        }

        func pickerView(_: UIPickerView, numberOfRowsInComponent _: Int) -> Int {
            wheel.rows.count
        }

        func pickerView(_: UIPickerView, rowHeightForComponent _: Int) -> CGFloat {
            wheel.rowHeight
        }

        func pickerView(
            _: UIPickerView,
            viewForRow row: Int,
            forComponent _: Int,
            reusing view: UIView?,
        ) -> UIView {
            let content = ScheduleRow(row: wheel.rows[row], dateWidth: wheel.dateWidth)
            let host = (view as? RowHost) ?? RowHost(content)
            host.show(content)
            return host
        }
    }
}

/// A wheel row's SwiftUI content, hosted.
private final class RowHost: UIView {
    private let controller: UIHostingController<ScheduleRow>

    init(_ content: ScheduleRow) {
        controller = UIHostingController(rootView: content)
        super.init(frame: .zero)
        controller.view.backgroundColor = .clear
        controller.view.translatesAutoresizingMaskIntoConstraints = false
        addSubview(controller.view)
        NSLayoutConstraint.activate([
            controller.view.leadingAnchor.constraint(equalTo: leadingAnchor),
            controller.view.trailingAnchor.constraint(equalTo: trailingAnchor),
            controller.view.topAnchor.constraint(equalTo: topAnchor),
            controller.view.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        isAccessibilityElement = true
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        nil
    }

    func show(_ content: ScheduleRow) {
        controller.rootView = content
    }
}
#endif

/// One of the wheel's rows, across the wheel's width: the date in its column, then the name.
struct ScheduleRow: View {
    let row: ScheduleWheel.Row
    let dateWidth: CGFloat

    /// The largest text size the rows grow to: the wheel's rows are as tall as two lines of it.
    static let largestSize = DynamicTypeSize.xxxLarge

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.sm) {
            VStack(alignment: .leading, spacing: 0) {
                Text(row.weekday)
                Text(row.monthDay)
            }
            .font(.ppWorkoutLengthNumber)
            .foregroundStyle(.pp(dateColor))
            .frame(width: dateWidth, alignment: .leading)
            Text(row.workout)
                .font(.ppWorkoutName)
                .foregroundStyle(.pp(row.kind == .done ? .textSecondary : .textPrimary))
                .lineLimit(2)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Spacing.md)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .dynamicTypeSize(...Self.largestSize)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.spoken)
    }

    private var dateColor: ColorToken {
        switch row.kind {
        case .done: .done
        case .today: .accent
        case .coming: .textSecondary
        }
    }
}

#Preview {
    let names = [
        "Don\u{2019}t feel like an old man yet",
        "Throwing my kids up in the air",
        "Foundation builder",
    ]
    let days = [28, 30, 1, 3, 4, 5, 7, 8]
    ScheduleWheel(days.indices.map { index in
        .init(
            weekday: "Day",
            monthDay: "Dec \(days[index])",
            spokenDate: "December \(days[index])",
            workout: names[index % names.count],
            kind: index < 2 ? .done : index == 2 ? .today : .coming,
        )
    }, resting: 2)
        .padding(Spacing.md)
        .frame(maxHeight: .infinity)
        .background(Color.pp(.background))
}
