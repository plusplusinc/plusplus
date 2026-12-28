import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// "Next time" over the numbers it asks for, as "Start in" is over its count, with a pill that has
/// them all take what was done, or once they have, puts them back. The heading keeps the pill's
/// height without one.
public struct NextTimeHeading: View {
    /// What the pill does.
    public enum Offer: Equatable {
        case useDone
        case undo

        var title: String {
            switch self {
            case .useDone: "Use what you did"
            case .undo: "Undo"
            }
        }
    }

    private let offer: Offer?
    private let action: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(_ offer: Offer?, action: @escaping () -> Void) {
        self.offer = offer
        self.action = action
    }

    public var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(spacing: Spacing.sm))
        layout {
            Text("Next time")
                .font(.ppFigureCaption)
                .foregroundStyle(.pp(.textSecondary))
                .fixedSize()
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            if let offer {
                Button(offer.title, action: action)
                    .buttonStyle(SmallPillStyle())
                    // Whole, wrapping at the largest text sizes rather than cut short.
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.7)
                    .multilineTextAlignment(.leading)
                    .layoutPriority(1)
                    .id(offer)
                    .transition(.opacity)
            }
        }
        .frame(minHeight: Touch.minimum)
        // Taller than a touch, the pill keeps clear of the numbers.
        .padding(.bottom, dynamicTypeSize.isAccessibilitySize ? Spacing.md : 0)
        .animation(.fade, value: offer)
    }
}

/// A gray capsule beside a heading, slimmer than `.pill` and taking touches as tall as one.
private struct SmallPillStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.ppRowDetail.weight(.semibold))
            .foregroundStyle(.pp(.textPrimary))
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.sm)
            .background(.pp(.pill), in: .capsule)
            .frame(minHeight: Touch.minimum)
            .contentShape(.rect)
            .keyPress(isPressed: configuration.isPressed)
    }
}

/// How many sets next time asks for, over its large numbers, "3 sets", with the chevrons the
/// current exercise has by what opens: a tap opens its exact values.
public struct NextSets: View {
    private let text: String
    private let open: () -> Void

    public init(_ text: String, open: @escaping () -> Void) {
        self.text = text
        self.open = open
    }

    public var body: some View {
        Button(action: open) {
            HStack(spacing: Spacing.xs) {
                Text(AttributedString.monoNumbers(text, font: .ppRowDetailNumber))
                    .foregroundStyle(.pp(.textSecondary))
                    .contentTransition(.opacity)
                Image(systemName: "chevron.up.chevron.down")
                    .fontWeight(.semibold)
                    .imageScale(.small)
                    .foregroundStyle(.pp(.rail))
                    .accessibilityHidden(true)
            }
            .font(.ppRowDetail)
            // A touch's room, taking none from the lines around it.
            .padding(.vertical, Spacing.md - Spacing.xs)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.vertical, Spacing.xs - Spacing.md)
        .accessibilityHint("Opens its values.")
        .accessibilityIdentifier("next.sets")
    }
}

/// One of the numbers next time asks for, large.
public struct StepFigure: Equatable, Identifiable {
    public let id: Int
    let number: String
    /// "lb".
    let unit: String
    /// "was 45", where it was changed.
    let was: String?
    let spoken: String
    let canGoUp: Bool
    let canGoDown: Bool

    public init(
        id: Int,
        number: String,
        unit: String,
        was: String?,
        spoken: String,
        canGoUp: Bool,
        canGoDown: Bool,
    ) {
        self.id = id
        self.number = number
        self.unit = unit
        self.was = was
        self.spoken = spoken
        self.canGoUp = canGoUp
        self.canGoDown = canGoDown
    }

    /// Whether its sets differ, "4–6".
    var isRange: Bool {
        number.contains("–")
    }

    var caption: String {
        was.map { "\(unit), \($0)" } ?? unit
    }
}

/// The current exercise's large figures, side by side, set by the chevrons beside each: a tap
/// steps it, and a hold keeps going. A tap on a figure opens its exact values. All are one size,
/// the largest that fits the longest, "6–10" or "102.5", beside its chevrons. At the
/// accessibility sizes they stand one over the other.
///
/// VoiceOver steps each with a swipe up or down.
public struct StepFigures: View {
    private let figures: [StepFigure]
    private let step: (Int, Bool) -> Void
    private let open: (Int) -> Void

    @State private var column: CGFloat = 0
    @State private var steps = 0
    @ScaledMetric(relativeTo: CurrentFigure.textStyle) private var size = CurrentFigure.size
    /// About a chevron's width.
    @ScaledMetric(relativeTo: .title2) private var chevron: CGFloat = 24
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `step` gets a figure's id and whether it goes up.
    public init(
        _ figures: [StepFigure],
        step: @escaping (Int, Bool) -> Void,
        open: @escaping (Int) -> Void,
    ) {
        self.figures = figures
        self.step = step
        self.open = open
    }

    /// The chevrons' column: a touch wide, or as wide as they are drawn at the largest text.
    private var chevrons: CGFloat {
        max(Touch.minimum, Spacing.sm + chevron)
    }

    /// How tall SF Mono's digits are, of its size.
    private static let digits: CGFloat = 0.705

    /// How wide the longest is at full size, SF Mono's characters all being as wide. Worked out
    /// rather than measured once drawn, which has a new number's size come after it, in a jump.
    private var widest: CGFloat {
        #if canImport(UIKit)
        let font = UIFont.monospacedSystemFont(ofSize: size, weight: .bold)
        let character = "0".size(withAttributes: [.font: font]).width
        #else
        let character = CGFloat(0)
        #endif
        return character * CGFloat(figures.map(\.number.count).max() ?? 0)
    }

    /// The figures' size, all of them the one that fits the longest.
    private var fitted: CGFloat {
        let room = column - chevrons
        guard widest > 0, column > 0, widest > room else { return size }
        return size * max(room, 0) / widest
    }

    public var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.lg))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.md))
        layout {
            ForEach(figures) { figure in
                view(figure)
                    // Its share whatever the number's width, before that is fitted to it, so the
                    // row's height is right from the first.
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                    .onGeometryChange(for: CGFloat.self, of: \.size.width) { column = $0 }
            }
            // One figure keeps to its half, as the current exercise's does.
            if figures.count == 1, !dynamicTypeSize.isAccessibilitySize {
                Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
            }
        }
        .sensoryFeedback(.picked, trigger: steps)
    }

    private func view(_ figure: StepFigure) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Button { open(figure.id) } label: {
                    Text(figure.number)
                        .font(.system(size: fitted, weight: .bold, design: .monospaced))
                        .foregroundStyle(.pp(.textPrimary))
                        .lineLimit(1)
                        .fixedSize()
                        .contentTransition(reduceMotion ? .opacity : .numericText())
                        .figureBox(size: fitted)
                        // Digits roll from one number to another, but not to a range, whose dash
                        // they'd cross: one fades as the other comes, and sooner, as the
                        // chevrons slide over it.
                        .id(figure.isRange)
                        .transition(.asymmetric(
                            insertion: .opacity,
                            removal: .opacity.animation(.quickChange),
                        ))
                        // As tall as a full-size one's digits, so a longer number moves nothing,
                        // and as far over its caption.
                        .frame(height: size * Self.digits)
                        // Taller than its chevrons, it keeps its own room.
                        .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? Spacing.sm : 0)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                VStack(spacing: 0) {
                    chevron("chevron.up", figure, isUp: true, isOn: figure.canGoUp)
                    chevron("chevron.down", figure, isUp: false, isOn: figure.canGoDown)
                }
                .padding(.vertical, -Spacing.sm)
            }
            Text(AttributedString.monoNumbers(figure.caption, font: .ppRowDetailNumber))
                .font(.ppFigureCaption)
                .foregroundStyle(.pp(.textSecondary))
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
                // As near a smaller number as a full-size one.
                .offset(y: (fitted - size) * Self.digits / 2)
        }
        // By them all, as one that grows shrinks the other.
        .animation(reduceMotion ? .fade : .nudge, value: figures)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Next time")
        .accessibilityValue(figure.spoken)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Opens its values.")
        .accessibilityAction { open(figure.id) }
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: go(figure, isUp: true)
            case .decrement: go(figure, isUp: false)
            @unknown default: break
            }
        }
        .accessibilityIdentifier("next.figure.\(figure.id)")
    }

    private func chevron(
        _ symbol: String,
        _ figure: StepFigure,
        isUp: Bool,
        isOn: Bool,
    ) -> some View {
        Button { go(figure, isUp: isUp) } label: {
            Image(systemName: symbol)
                .font(.system(.title2, weight: .semibold))
                .foregroundStyle(.pp(isOn ? .textPrimary : .rail))
                // A pair by its number, as the current exercise's, each with a touch's room, and
                // closer beside a smaller number, so the lower keeps off the caption.
                .padding(.leading, Spacing.sm)
                .padding(isUp ? .bottom : .top, Spacing.sm * fitted / size)
                .frame(
                    width: chevrons,
                    height: Touch.minimum,
                    alignment: isUp ? .bottomLeading : .topLeading,
                )
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .disabled(!isOn)
    }

    private func go(_ figure: StepFigure, isUp: Bool) {
        guard isUp ? figure.canGoUp : figure.canGoDown else { return }
        steps += 1
        step(figure.id, isUp)
    }
}
