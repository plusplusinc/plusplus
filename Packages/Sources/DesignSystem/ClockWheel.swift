#if os(iOS)
import SwiftUI
import UIKit

/// The system's wheels for a time of day, in steps of `step` minutes, on the `locale`'s clock:
/// hour, minute, and on a 12-hour clock its AM and PM, before the hour where the locale writes
/// them there. As on the system's clock, the hours and minutes go around, and an hour turned past
/// noon or midnight turns AM to PM. Its numbers grow with the text.
///
/// One `UIPickerView`, with one band across, as `RangeWheels`. Not SwiftUI's `DatePicker`, which
/// has no step, nor `UIDatePicker`, which has one but keeps its time from before a turn until
/// the turn settles: closed sooner, it lost it.
///
/// It reports a time as a wheel settles (`onSet`), and, still turning as it goes away or the app
/// leaves the front, the one in its band then: UIKit doesn't say where a spin will stop. It turns
/// to a time handed to it only when that is another than before, so nothing drawn anew stops a
/// turn, and jumps there with Reduce Motion. VoiceOver reads a wheel as "Monday, hour", after
/// `label`, and steps it with a swipe.
public struct ClockWheel: UIViewRepresentable {
    let label: String
    let minutes: Int
    let step: Int
    let locale: Locale
    let onSet: (Int) -> Void

    /// `minutes` are after midnight, as `onSet` gives them.
    public init(
        label: String,
        minutes: Int,
        step: Int,
        locale: Locale,
        onSet: @escaping (Int) -> Void,
    ) {
        self.label = label
        self.minutes = minutes
        self.step = step
        self.locale = locale
        self.onSet = onSet
    }

    public func makeUIView(context: Context) -> ClockWheelView {
        let view = ClockWheelView()
        update(view, context: context, animated: false)
        return view
    }

    public func updateUIView(_ view: ClockWheelView, context: Context) {
        update(view, context: context, animated: true)
    }

    private func update(_ view: ClockWheelView, context: Context, animated: Bool) {
        view.onSet = onSet
        view.label = label
        view.configure(
            step: step,
            locale: locale,
            category: UIContentSizeCategory(context.environment.dynamicTypeSize),
            color: UIColor(
                cgColor: Color.pp(.textPrimary).resolve(in: context.environment).cgColor,
            ),
        )
        view.reduceMotion = context.environment.accessibilityReduceMotion
        view.turn(to: minutes, animated: animated && !view.reduceMotion)
    }

    public func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiView: ClockWheelView,
        context _: Context,
    ) -> CGSize? {
        CGSize(width: proposal.width ?? 320, height: uiView.height)
    }

    public static func dismantleUIView(_ view: ClockWheelView, coordinator _: ()) {
        view.land()
    }
}

/// `ClockWheel`'s view.
public final class ClockWheelView: UIPickerView, UIPickerViewDataSource, UIPickerViewDelegate,
    UIPickerViewAccessibilityDelegate
{
    private enum Part {
        case hour
        case minute
        case period
    }

    var onSet: (Int) -> Void = { _ in }
    var label = ""
    var reduceMotion = false

    private var parts: [Part] = []
    private var hours: [String] = []
    private var minutes: [String] = []
    private var periods: [String] = []
    private var step = 5
    private var locale: Locale?
    private var category: UIContentSizeCategory?
    private var color = UIColor.label
    private var font = UIFont.systemFont(ofSize: numberSize)

    /// As last handed in or reported; nil before either.
    private var time: Int?
    /// The period's row as last settled: at another, the period was turned, not the hour.
    private var settledPeriod = 0

    /// The numbers' size at the default text size, scaled as `title2`.
    private static let numberSize: CGFloat = 22
    /// The room above and below a number in its row, and to its sides.
    private static let rowPadding: CGFloat = 7
    private static let sidePadding: CGFloat = 26
    /// How many times around a wheel that goes around holds: more than anyone turns it.
    private static let turns = 200
    private static let noon = 12

    /// How tall the wheels stand: five rows.
    var height: CGFloat {
        rowHeight * 5
    }

    private var rowHeight: CGFloat {
        ceil(font.lineHeight + Self.rowPadding)
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        dataSource = self
        delegate = self
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(land),
            name: UIApplication.willResignActiveNotification,
            object: nil,
        )
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func configure(step: Int, locale: Locale, category: UIContentSizeCategory, color: UIColor) {
        guard step != self.step || locale != self.locale || category != self.category
            || color != self.color
        else { return }
        self.step = step
        self.locale = locale
        self.category = category
        self.color = color
        font = UIFontMetrics(forTextStyle: .title2).scaledFont(
            for: .systemFont(ofSize: Self.numberSize),
            compatibleWith: UITraitCollection(preferredContentSizeCategory: category),
        )
        let onTheHour = (0 ..< 24).map { ClockTime(minutes: $0 * 60, locale: locale) }
        hours = onTheHour.map(\.hour)
        minutes = stride(from: 0, to: 60, by: step)
            .map { ClockTime(minutes: $0, locale: locale).minute }
        periods = [onTheHour[0], onTheHour[Self.noon]].compactMap(\.period)
        parts = [.hour, .minute]
        if !periods.isEmpty {
            parts.insert(.period, at: onTheHour[0].isPeriodFirst ? 0 : 2)
        }
        reloadAllComponents()
        if let time {
            show(time, animated: false)
        }
    }

    /// Turns to `time`, unless it is there already or a wheel is being turned from it.
    func turn(to time: Int, animated: Bool) {
        guard time != self.time else { return }
        self.time = time
        show(time, animated: animated)
    }

    private func show(_ time: Int, animated: Bool) {
        // From the middle of its rows at first, then by the nearest way around.
        select(.hour, time / 60, of: hours.count, animated: animated)
        select(.minute, time % 60 / step, of: minutes.count, animated: animated)
        settledPeriod = time / 60 / Self.noon
        select(.period, settledPeriod, animated: animated)
    }

    private func select(_ part: Part, _ value: Int, of count: Int, animated: Bool) {
        let now = row(of: part)
        let from = now < count ? count * Self.turns / 2 : now
        let ahead = (value - from % count + count) % count
        select(part, from + (ahead > count / 2 ? ahead - count : ahead), animated: animated)
    }

    private func select(_ part: Part, _ row: Int, animated: Bool) {
        guard let component = parts.firstIndex(of: part) else { return }
        if selectedRow(inComponent: component) != row {
            selectRow(row, inComponent: component, animated: animated)
        }
    }

    /// The row in the band, as UIKit has it: while a finger's spin runs on, the one going by;
    /// while the wheel turns itself (`selectRow`), at once the one it turns to.
    private func row(of part: Part) -> Int {
        parts.firstIndex(of: part).map(selectedRow(inComponent:)) ?? 0
    }

    /// Reports the time in the band, if it is another than before.
    @objc func land() {
        guard !hours.isEmpty, !minutes.isEmpty else { return }
        var hour = row(of: .hour) % hours.count
        if !periods.isEmpty, row(of: .period) != settledPeriod {
            hour = hour % Self.noon + row(of: .period) * Self.noon
        }
        let landed = hour * 60 + row(of: .minute) % minutes.count * step
        // A time off the steps is left alone until a wheel leaves its row.
        guard let time, landed != time - time % step else { return }
        self.time = landed
        onSet(landed)
    }

    private func width(of texts: [String]) -> CGFloat {
        let widths = texts.map { ($0 as NSString).size(withAttributes: [.font: font]).width }
        return ceil(widths.max() ?? 0) + Self.sidePadding
    }

    private func texts(of part: Part) -> [String] {
        switch part {
        case .hour: hours
        case .minute: minutes
        case .period: periods
        }
    }

    // MARK: Picker

    public func numberOfComponents(in _: UIPickerView) -> Int {
        parts.count
    }

    public func pickerView(_: UIPickerView, numberOfRowsInComponent component: Int) -> Int {
        let count = texts(of: parts[component]).count
        return parts[component] == .period ? count : count * Self.turns
    }

    public func pickerView(_: UIPickerView, widthForComponent component: Int) -> CGFloat {
        width(of: texts(of: parts[component]))
    }

    public func pickerView(_: UIPickerView, rowHeightForComponent _: Int) -> CGFloat {
        rowHeight
    }

    public func pickerView(
        _: UIPickerView,
        viewForRow row: Int,
        forComponent component: Int,
        reusing view: UIView?,
    ) -> UIView {
        let texts = texts(of: parts[component])
        let cell = (view as? UILabel) ?? UILabel()
        cell.text = texts[row % texts.count]
        cell.font = font
        cell.textColor = color
        cell.textAlignment = .center
        cell.isAccessibilityElement = true
        return cell
    }

    public func pickerView(_: UIPickerView, didSelectRow _: Int, inComponent component: Int) {
        let hour = row(of: .hour)
        switch parts[component] {
        case .hour:
            // Past noon or midnight, the other half of the day.
            settledPeriod = hour % 24 / Self.noon
            select(.period, settledPeriod, animated: !reduceMotion)
        case .period:
            // The same hour in the other half: its row reads the same, so nothing turns.
            let period = row(of: .period)
            if hour % 24 / Self.noon != period {
                select(.hour, hour + (period == 0 ? -Self.noon : Self.noon), animated: false)
            }
            settledPeriod = period
        case .minute:
            break
        }
        land()
    }

    public func pickerView(
        _: UIPickerView,
        accessibilityLabelForComponent component: Int,
    ) -> String? {
        let part = switch parts[component] {
        case .hour: "hour"
        case .minute: "minutes"
        case .period: periods.joined(separator: " or ")
        }
        return "\(label), \(part)"
    }
}

#Preview {
    @Previewable @State var minutes = 1080
    ClockWheel(label: "Monday", minutes: minutes, step: 5, locale: .current) { minutes = $0 }
        .background(Color.pp(.background))
}
#endif
