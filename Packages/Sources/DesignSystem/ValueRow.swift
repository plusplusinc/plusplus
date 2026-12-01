import SwiftUI

/// Which of a `ValueRow`'s two keys stepped it, by a press or a VoiceOver swipe.
public enum StepKey: Sendable, Hashable {
    case decrease
    case increase
}

/// A value under its label on a rounded fill, the label leading and the value trailing, with
/// numbers in SF Mono, and an optional note under the label. Tapping anywhere on it opens a − / +
/// stepper inside it, under the value, and tapping again closes it. A key that can't step is
/// disabled. An optional tag sits, quiet, before the value ("Auto"), or under it at the
/// accessibility sizes: always laid out, it only fades with `showsTag`, so nothing in the row
/// moves or rewraps as it comes and goes. While it's open, an optional accessory sits under the
/// stepper inside its fill, past a hairline, and an optional footer sits under the fill, as a
/// grouped list's footer does; both go through `accessibilityShown`, so neither may keep `@State`
/// of its own. VoiceOver reads the row as one element, its value in words and then its tag while
/// it shows, and steps it with a swipe up or down. An optional `ValueRuler` sits under the keys,
/// edge to edge of the fill; with one, the value's digits roll up or down by the way `number`
/// went (`change`), a time's units each kept in place as its shape changes (`TimePiece`), a
/// weight's number apart from its unit. With Reduce Motion a new number crossfades, the old value
/// and the new each at its own place, and nothing beside it moves.
public struct ValueRow<Accessory: View, Footer: View>: View {
    private let label: String
    private let note: String?
    private let value: String
    private let number: Double?
    private let tag: String?
    private let showsTag: Bool
    private let accessory: Accessory?
    private let footer: Footer?
    private let ruler: ValueRuler?
    private let spokenValue: String
    private let isOpen: Bool
    private let canDecrease: Bool
    private let canIncrease: Bool
    private let onToggle: () -> Void
    private let onStep: (StepKey) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// One inset on every side of the fill, for everything in it: the label, the value, the
    /// keys, the accessory, and the room between them. Siblings, the keys here and a sheet's rows
    /// and chips, sit `Spacing.sm` apart.
    private static var inset: CGFloat {
        Spacing.md
    }

    private static var keyHeight: CGFloat {
        60
    }

    /// Tighter than concentric with the keys (inset + `Radius.key`), which made a closed row
    /// read as a pill.
    private static var cornerRadius: CGFloat {
        Spacing.sm + Radius.key
    }

    /// `onStep` gets the key that stepped, each only while its `can` is true.
    /// Without an accessory there's no hairline, and without a footer no room under the fill:
    /// pass nil, not an empty view, for a row that has none. Pass an optional value
    /// (`value.map { … }`), never an `if let` in a view builder, which builds a view that is never
    /// nil.
    public init(
        label: String,
        note: String? = nil,
        value: String,
        number: Double? = nil,
        tag: String? = nil,
        showsTag: Bool = true,
        spokenValue: String,
        isOpen: Bool,
        canDecrease: Bool,
        canIncrease: Bool,
        onToggle: @escaping () -> Void,
        onStep: @escaping (StepKey) -> Void,
        ruler: ValueRuler? = nil,
        accessory: Accessory?,
        footer: Footer?,
    ) {
        self.label = label
        self.note = note
        self.value = value
        self.number = number
        self.tag = tag
        self.showsTag = showsTag
        self.accessory = accessory
        self.footer = footer
        self.ruler = ruler
        self.spokenValue = spokenValue
        self.isOpen = isOpen
        self.canDecrease = canDecrease
        self.canIncrease = canIncrease
        self.onToggle = onToggle
        self.onStep = onStep
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: 0) {
                header
                region
            }
            .background(Color.pp(.surface), in: .rect(cornerRadius: Self.cornerRadius))
            if let footer {
                // Inset to the label, in a grouped list's footer type, and shown only while open.
                footer
                    .font(.ppRowDetail)
                    .foregroundStyle(.pp(.textSecondary))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Self.inset)
                    .padding(.vertical, Spacing.sm)
                    .opacity(isOpen ? 1 : 0)
                    .accessibilityShown(isOpen)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: isOpen ? nil : 0, alignment: .top)
                    .clipped()
            }
        }
    }

    /// The whole row opens and closes its stepper. It's a tap, not a `Button`: a button's label
    /// trailed its row's fill by a quarter second as rows above it opened or closed.
    /// At the accessibility sizes the value goes under its label, so neither breaks mid-word.
    private var header: some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(spacing: Spacing.sm))
        return layout {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(label)
                    .font(.ppRowTitle)
                    .foregroundStyle(.pp(.textPrimary))
                if let note {
                    Text(note)
                        .font(.ppRowDetail)
                        .foregroundStyle(.pp(.textSecondary))
                }
            }
            if !stacked {
                Spacer()
            }
            // The tag sits before the value in a row, on its far side from the label. Stacked, it
            // takes its own line under the value, so its reserved room never narrows the value
            // and breaks it mid-unit ("2:30" over "min").
            let valueLayout = stacked
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
                : AnyLayout(HStackLayout(spacing: Spacing.sm))
            valueLayout {
                if !stacked {
                    tagView
                }
                if reduceMotion {
                    // A new number is a new view, faded in at its own place over the old one
                    // fading at its own: the pieces never move between the two.
                    ZStack(alignment: stacked ? .topLeading : .topTrailing) {
                        valueText(stacked: stacked)
                            .id(changeKey)
                            .transition(.opacity.animation(ValueRow<EmptyView, EmptyView>.change))
                    }
                } else {
                    valueText(stacked: stacked)
                }
                if stacked {
                    tagView
                }
            }
            // With Reduce Motion a new number takes its place, and the tag its place beside it, at
            // once. Animated, a time's "0m" slid 10 pt as its seconds went between one digit and
            // two, and the new "10" drew over its "m". Keyed on the number, not the text: as the
            // row opens or shuts its text changes shape ("30s", "0m 30s") while the row itself
            // moves, and laid out at once there, the value jumped ahead of its row.
            .transaction(value: changeKey) { transaction in
                if reduceMotion {
                    transaction.animation = nil
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // The same room above and below whether or not there's a note.
        .padding(Self.inset)
        .contentShape(.rect)
        .onTapGesture(perform: onToggle)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(note.map { "\(label), \($0)" } ?? label)
        .accessibilityValue(spokenValueAndTag)
        .accessibilityHint(isOpen ? "Closes its stepper." : "Opens a stepper.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onToggle() }
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: step(.increase)
            case .decrement: step(.decrease)
            @unknown default: break
            }
        }
    }

    /// The stepper under the value, always laid out: the region shows only as much of it as its
    /// height allows, so nothing draws past its edges, and the stepper, held to its top, fades
    /// in and out as it opens and closes.
    private var region: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Hidden apart from the accessory, keeping the stateful ruler out of either copy.
            keys
                .accessibilityShown(isOpen)
                // The header's padding is the room above the keys.
                .padding([.bottom, .horizontal], Self.inset)
            if let ruler {
                // Edge to edge of the fill, under the keys.
                ruler.shown(isOpen)
                    .padding(.bottom, Self.inset)
            }
            if let accessory {
                // A Settings group's divider: inset to the label, two pixels thick.
                Rectangle()
                    .fill(.pp(.separator))
                    .frame(height: 2 / displayScale)
                    .padding(.leading, Self.inset)
                accessory
                    .accessibilityShown(isOpen)
                    .padding(Self.inset)
            }
        }
        // At its own height even while closed, so nothing in it, and no gap measured from it,
        // changes as it opens.
        .fixedSize(horizontal: false, vertical: true)
        .opacity(isOpen ? 1 : 0)
        .allowsHitTesting(isOpen)
        // Once for the pair of keys, so a step plays one tick.
        // On the number, not the text, which changes shape as the row opens and shuts.
        .sensoryFeedback(.selection, trigger: changeKey)
        .frame(maxWidth: .infinity)
        .frame(height: isOpen ? nil : 0, alignment: .top)
        .clipped()
    }

    private var keys: some View {
        HStack(spacing: Spacing.sm) {
            stepKey("Decrease", "minus", .decrease)
                .disabled(!canDecrease)
            stepKey("Increase", "plus", .increase)
                .disabled(!canIncrease)
        }
    }

    @ViewBuilder
    private func valueText(stacked: Bool) -> some View {
        if ruler != nil {
            RulerValue(value: value, number: number)
        } else {
            ValueText(text: value, number: number)
                .multilineTextAlignment(stacked ? .leading : .trailing)
        }
    }

    private var changeKey: ValueChange {
        ValueChange(number: number, value: value)
    }

    /// Always laid out, so nothing moves as it shows or hides; hidden, VoiceOver skips it.
    @ViewBuilder private var tagView: some View {
        if let tag {
            let label = Text(tag)
                .font(.ppCaption)
                .foregroundStyle(.pp(.textSecondary))
                .padding(.horizontal, Spacing.sm)
                .padding(.vertical, Spacing.xxs)
                .background(Color.pp(.background), in: .rect(cornerRadius: Radius.sm))
            Group {
                if reduceMotion {
                    // Only the fade animates: the tag's place beside a new number changes at
                    // once, with it.
                    label.animation(ValueRow<EmptyView, EmptyView>.change) {
                        $0.opacity(showsTag ? 1 : 0)
                    }
                } else {
                    label.opacity(showsTag ? 1 : 0)
                }
            }
            .accessibilityShown(showsTag)
        }
    }

    private var spokenValueAndTag: String {
        guard showsTag, let tag else { return spokenValue }
        return "\(spokenValue), \(tag)"
    }

    private func stepKey(_ title: String, _ image: String, _ key: StepKey) -> some View {
        Button {
            step(key)
        } label: {
            // The whole key is the button, not just its glyph.
            Label(title, systemImage: image)
                .labelStyle(.iconOnly)
                .font(.ppButton)
                .foregroundStyle(.pp(.textPrimary))
                .frame(maxWidth: .infinity, minHeight: Self.keyHeight)
                .background(Color.pp(.background), in: .rect(cornerRadius: Radius.key))
                .contentShape(.rect(cornerRadius: Radius.key))
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
    }

    private func step(_ key: StepKey) {
        guard key == .increase ? canIncrease : canDecrease else { return }
        withAnimation(ValueRow<EmptyView, EmptyView>.change) {
            onStep(key)
        }
    }
}

extension ValueRow where Accessory == EmptyView, Footer == EmptyView {
    /// How a row opens and closes: the caller animates `isOpen` with it.
    public static var motion: Animation {
        .snappy(duration: 0.25)
    }

    /// How a value changes, by a step, a ruler's tick, or a switch: its digits roll in this.
    public static var change: Animation {
        .snappy(duration: 0.15)
    }

    /// A row with nothing under its stepper or its fill.
    public init(
        label: String,
        note: String? = nil,
        value: String,
        number: Double? = nil,
        tag: String? = nil,
        showsTag: Bool = true,
        spokenValue: String,
        isOpen: Bool,
        canDecrease: Bool,
        canIncrease: Bool,
        onToggle: @escaping () -> Void,
        onStep: @escaping (StepKey) -> Void,
    ) {
        self.init(
            label: label,
            note: note,
            value: value,
            number: number,
            tag: tag,
            showsTag: showsTag,
            spokenValue: spokenValue,
            isOpen: isOpen,
            canDecrease: canDecrease,
            canIncrease: canIncrease,
            onToggle: onToggle,
            onStep: onStep,
            accessory: nil,
            footer: nil,
        )
    }
}

#Preview {
    @Previewable @State var open = 1
    @Previewable @State var reps = 10
    VStack(spacing: Spacing.sm) {
        ValueRow(
            label: "Rounds",
            note: "Shared with Pull-up",
            value: "3",
            spokenValue: "3 sets",
            isOpen: open == 0,
            canDecrease: false,
            canIncrease: true,
            onToggle: { withAnimation(ValueRow.motion) { open = open == 0 ? -1 : 0 } },
            onStep: { _ in },
        )
        ValueRow(
            label: "Reps",
            value: "\(reps) per side",
            spokenValue: "\(reps) reps per side",
            isOpen: open == 1,
            canDecrease: true,
            canIncrease: true,
            onToggle: { withAnimation(ValueRow.motion) { open = open == 1 ? -1 : 1 } },
            onStep: { reps += $0 == .increase ? 1 : -1 },
        )
        ValueRow(
            label: "Weight",
            value: "20 lb/side",
            spokenValue: "20 pounds per side",
            isOpen: open == 2,
            canDecrease: true,
            canIncrease: true,
            onToggle: { withAnimation(ValueRow.motion) { open = open == 2 ? -1 : 2 } },
            onStep: { _ in },
        )
    }
    .padding()
    .background(Color.pp(.background))
}
