import SwiftUI

/// The heart rate against the target a ride's set holds it to, as `HeartRateBar` draws it.
public nonisolated struct HeartRateHold: Equatable, Sendable {
    public enum Place: Sendable {
        /// Outside, and not said to be too low or too high.
        case notReached
        case inRange
        case tooLow
        case tooHigh
    }

    /// Whole beats a minute, both in the target; nil for an end it doesn't have.
    let low: Int?
    let high: Int?
    /// The target as it reads, "121–138", and as VoiceOver says it, "121 to 138".
    public let target: String
    let spokenTarget: String
    /// The newest reading; nil with none fresh.
    let reading: Reading?
    let isPaused: Bool

    public struct Reading: Equatable, Sendable {
        let beats: Int
        /// The number as it shows.
        let text: String
        let place: Place

        public init(beats: Int, text: String, place: Place) {
            self.beats = beats
            self.text = text
            self.place = place
        }
    }

    public init(
        low: Int?,
        high: Int?,
        target: String,
        spokenTarget: String,
        reading: Reading?,
        isPaused: Bool,
    ) {
        self.low = low
        self.high = high
        self.target = target
        self.spokenTarget = spokenTarget
        self.reading = reading
        self.isPaused = isPaused
    }

    /// "Heart rate 114, below your target, 121 to 138".
    var spoken: String {
        guard let reading else {
            return String(localized: "Heart rate, no reading, your target, \(spokenTarget)")
        }
        let isBelow = low.map { reading.beats < $0 } == true
        let place = switch reading.place {
        case .inRange: String(localized: "in your target")
        case .notReached where isBelow, .tooLow: String(localized: "below your target")
        case .notReached, .tooHigh: String(localized: "above your target")
        }
        return String(localized: "Heart rate \(reading.text), \(place), \(spokenTarget)")
    }
}

/// A line with the target as a slot at its middle, outlined green, and the heart rate as a marker
/// that rides along the line and into it, its red heart beating (`HeartMark`). The marker's edge
/// rests inside the slot's end at the target's low and at its high; outside, it goes on past the
/// slot, to the line's end `HeartRateBarLayout.farthest` beats out. In the target the slot is
/// filled green; it stays filled a few beats outside, until the heart rate is said to be too low or
/// too high. Then three chevrons in the empty slot point the way it has to go, coming in one after
/// another from dim to bright, and hold still. With no reading, or paused, the slot's outline is
/// gray, with nothing in it; with no reading there is no marker, and its room stays. Under the
/// slot, where `showsTarget`, "target 121–138", always.
///
/// A new reading moves the marker on `.roll`; with Reduce Motion, at once. The marker, its number,
/// and the slot grow with the text size, up to `mostGrowth`, where they still leave the marker
/// line to move on.
public struct HeartRateBar: View {
    let hold: HeartRateHold
    let measures: Measures
    let showsTarget: Bool

    @ScaledMetric private var typeScale: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The bar's sizes at the default text size.
    public struct Measures: Sendable {
        let slot: CGSize
        let marker: CGSize
        let line: CGFloat
        let outline: CGFloat
        let number: CGFloat
        let textStyle: Font.TextStyle
        /// The page's own color, which the empty slot shows.
        let page: Color

        public static let phone = Self(
            slot: CGSize(width: 132, height: 40),
            marker: CGSize(width: 78, height: 32),
            line: 4,
            outline: 2,
            number: 20,
            textStyle: .title3,
            page: .pp(.background),
        )
        public static let watch = Self(
            slot: CGSize(width: 62, height: 28),
            marker: CGSize(width: 47, height: 22),
            line: 3,
            outline: 2,
            number: 13,
            textStyle: .footnote,
            // The Watch's pages are black, not its palette's ground.
            page: .black,
        )
    }

    private static let mostGrowth: CGFloat = 1.6

    public init(_ hold: HeartRateHold, measures: Measures = .phone, showsTarget: Bool = true) {
        self.hold = hold
        self.measures = measures
        self.showsTarget = showsTarget
        _typeScale = ScaledMetric(wrappedValue: 1, relativeTo: measures.textStyle)
    }

    public var body: some View {
        VStack(spacing: Spacing.sm) {
            GeometryReader { proxy in
                bar(HeartRateBarLayout(
                    width: proxy.size.width,
                    slot: measures.slot.width * scale,
                    marker: measures.marker.width * scale,
                    inset: (measures.slot.height - measures.marker.height) / 2 * scale,
                ))
            }
            .frame(height: measures.slot.height * scale)
            if showsTarget {
                AfterText(after: .init(label: String(localized: "target"), hold.target))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(hold.spoken)
    }

    private var scale: CGFloat {
        min(typeScale, Self.mostGrowth)
    }

    private var isQuiet: Bool {
        hold.isPaused || hold.reading == nil
    }

    private var place: HeartRateHold.Place? {
        isQuiet ? nil : hold.reading?.place
    }

    private func bar(_ layout: HeartRateBarLayout) -> some View {
        let middle = measures.slot.height * scale / 2
        return ZStack {
            Capsule()
                .fill(.pp(.toDo))
                .frame(height: measures.line)
            slot
                .animation(.fade, value: place)
            chevrons(.tooLow, layout)
            chevrons(.tooHigh, layout)
            ZStack {
                if let reading = hold.reading {
                    marker(reading)
                        .position(
                            x: layout.center(of: reading.beats, low: hold.low, high: hold.high),
                            y: middle,
                        )
                        .animation(reduceMotion ? nil : .roll, value: reading.beats)
                        .transition(.opacity)
                }
            }
            .animation(.fade, value: hold.reading == nil)
        }
    }

    /// Over the line, which shows through none of it.
    private var slot: some View {
        // Circular ends: the default's smoothed ones meet the line's sides in a visible corner.
        Capsule(style: .circular)
            .fill(place == .inRange ? .pp(.accent) : measures.page)
            .overlay {
                Capsule(style: .circular).strokeBorder(
                    .pp(isQuiet ? .toDo : place == .inRange ? .accent : .accentThin),
                    lineWidth: measures.outline,
                )
            }
            .frame(width: measures.slot.width * scale)
    }

    private func marker(_ reading: HeartRateHold.Reading) -> some View {
        HStack(spacing: Spacing.xs * measures.number / 20 * scale) {
            HeartMark(
                isFilled: true,
                fill: hold.isPaused ? .pp(.textSecondary) : .pp(.heartRate),
                rate: hold.isPaused ? nil : reading.beats,
            )
            .font(.system(size: measures.number * scale * 0.75))
            Text(verbatim: reading.text)
                .font(.system(size: measures.number * scale, weight: .bold, design: .monospaced))
                .foregroundStyle(.pp(hold.isPaused ? .textSecondary : .textPrimary))
                .contentTransition(reduceMotion ? .identity : .numericText())
                .lineLimit(1)
        }
        .frame(
            width: measures.marker.width * scale,
            height: measures.marker.height * scale,
        )
        .background(.pp(place == .inRange ? .background : .pill), in: .capsule(style: .circular))
        .animation(.fade, value: place)
    }

    /// Those for `way`, in the part of the slot the marker leaves clear at the line's end.
    private func chevrons(_ way: HeartRateHold.Place, _ layout: HeartRateBarLayout) -> some View {
        let isShown = place == way
        let isLow = way == .tooLow
        return HStack(spacing: Spacing.xxs * scale) {
            ForEach(0 ..< 3, id: \.self) { index in
                let turn = isLow ? index : 2 - index
                Image(systemName: isLow ? "chevron.right" : "chevron.left")
                    .opacity(isShown ? Self.chevronOpacities[turn] : 0)
                    .animation(
                        isShown ? .fade.delay(Double(turn) * Motion.quickChange) : .fade,
                        value: isShown,
                    )
            }
        }
        .font(.system(size: measures.number * scale * 0.8, weight: .bold))
        .foregroundStyle(.pp(.accentThin))
        .position(
            x: layout.chevronCenter(isLow: isLow),
            y: measures.slot.height * scale / 2,
        )
    }

    /// From the first, behind, to the one nearest where the heart rate has to go.
    private static let chevronOpacities = [0.4, 0.7, 1]
}

/// Where the marker and the chevrons stand along a bar `width` wide.
nonisolated struct HeartRateBarLayout: Equatable {
    let width: CGFloat
    let slot: CGFloat
    let marker: CGFloat
    /// Between the marker's edge and the slot's, at the target's low and high.
    let inset: CGFloat

    /// The beats outside at which the marker reaches the line's end.
    static let farthest = 8.0
    /// The beats a target with one end spans in the slot.
    static let openSpan = 20

    /// The marker's middle at `beats`.
    func center(of beats: Int, low: Int?, high: Int?) -> CGFloat {
        let atLow = (width - slot) / 2 + inset + marker / 2
        let atHigh = width - atLow
        let from = low ?? (high ?? 0) - Self.openSpan
        let to = high ?? from + Self.openSpan
        let past = beats < from ? beats - from : max(beats - to, 0)
        guard past == 0 else {
            // An end the target doesn't have can't be passed.
            guard (past < 0 ? low : high) != nil else { return past < 0 ? atLow : atHigh }
            let share = min(abs(Double(past)) / Self.farthest, 1)
            let (edge, end) = past < 0 ? (atLow, marker / 2) : (atHigh, width - marker / 2)
            return edge + (end - edge) * share
        }
        let share = Double(beats - from) / Double(max(to - from, 1))
        return atLow + (atHigh - atLow) * share
    }

    /// The chevrons' middle: the slot's, or, where the marker at the line's end reaches into the
    /// slot, the middle of what it leaves.
    func chevronCenter(isLow: Bool) -> CGFloat {
        let start = (width - slot) / 2
        let center = (max(start, marker) + start + slot) / 2
        return isLow ? center : width - center
    }
}

extension HeartRateHold {
    static func sample(_ beats: Int?, _ place: Place = .inRange, isPaused: Bool = false) -> Self {
        Self(
            low: 121,
            high: 138,
            target: "121–138",
            spokenTarget: "121 to 138",
            reading: beats.map { Reading(beats: $0, text: "\($0)", place: place) },
            isPaused: isPaused,
        )
    }
}

#Preview {
    VStack(spacing: Spacing.lg) {
        HeartRateBar(.sample(129))
        HeartRateBar(.sample(114, .tooLow))
        HeartRateBar(.sample(145, .tooHigh))
        HeartRateBar(.sample(112, .notReached))
        HeartRateBar(.sample(nil))
        HeartRateBar(.sample(129, isPaused: true))
        HeartRateBar(.sample(129), measures: .watch, showsTarget: false)
            .frame(width: 168)
    }
    .padding()
    .background(Color.pp(.background))
}
