import SwiftUI

/// A one-time ask on a screen's ground, no card: one wide green pill (`.greenPill`), as tall as
/// `height`, filling the width, and an × trailing it, a tap target wide, in the secondary text
/// color, read by VoiceOver as "Dismiss". It draws nothing of its coming and going; whoever
/// shows it closes its room, as Log does with `CutAway`, and swaps it for its note
/// (`PromptNote`) with `promptSwap(isNote:reduceMotion:)`.
public struct PromptRow: View {
    private let title: String
    private let take: () -> Void
    private let dismiss: () -> Void

    /// The pill's height at the default text size, a step above a tap target's.
    static let height: CGFloat = 50

    public init(_ title: String, take: @escaping () -> Void, dismiss: @escaping () -> Void) {
        self.title = title
        self.take = take
        self.dismiss = dismiss
    }

    public var body: some View {
        HStack(spacing: Spacing.xs) {
            Button(title, action: take)
                .buttonStyle(.greenPill(height: Self.height))
            DismissMark(action: dismiss)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The × that dismisses an ask, a tap target wide and as tall as what it stands beside.
struct DismissMark: View {
    let action: () -> Void

    @ScaledMetric(relativeTo: .body) private var width = Touch.minimum

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.ppRowDetail)
                .fontWeight(.semibold)
                .foregroundStyle(.pp(.textSecondary))
                .frame(width: width)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Dismiss")
    }
}

/// What a dismissed or answered prompt leaves for a moment in its place: its sentence leading, in
/// the secondary text color, and an OK pill trailing that fills with the done purple from its
/// leading edge as a rest's key does (`KeyFill`), from `fillDelay` after it shows, over
/// `fillLength`; full, the note calls `end` on its own, and OK calls it sooner. With Reduce
/// Motion on, or VoiceOver running, nothing fills and nothing times it: it stays until OK.
public struct PromptNote: View {
    private let text: String
    private let end: () -> Void

    static let fillDelay = 0.4
    static let fillLength = 5.0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    /// The fill; nil while nothing fills.
    @State private var fill: KeyFill?
    /// Whether it starts its own fill and timer as it shows; not for a fill drawn held.
    private let isTimed: Bool

    public init(_ text: String, end: @escaping () -> Void) {
        self.text = text
        self.end = end
        isTimed = true
    }

    /// The note with its fill held at `fill`, or none, and no timer, as a snapshot draws it.
    init(_ text: String, held fill: KeyFill?) {
        self.text = text
        end = { }
        _fill = State(initialValue: fill)
        isTimed = false
    }

    public var body: some View {
        HStack(spacing: Spacing.sm) {
            Text(text)
                .font(.ppRowDetail)
                .foregroundStyle(.pp(.textSecondary))
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            Button("OK", action: end)
                .buttonStyle(.pill(filling: fill))
                .fixedSize()
        }
        .frame(minHeight: PromptRow.height)
        // Again as Reduce Motion or VoiceOver changes: turned on mid-fill, the fill and its timer
        // stop and the note stays until OK.
        .task(id: isTimed && !reduceMotion && !voiceOver) {
            guard isTimed, !reduceMotion, !voiceOver else {
                if isTimed {
                    fill = nil
                }
                return
            }
            let ends = Date.now.addingTimeInterval(Self.fillDelay + Self.fillLength)
            fill = KeyFill(length: Self.fillLength, state: .running(ends: ends))
            do {
                try await Task.sleep(for: .seconds(ends.timeIntervalSinceNow), tolerance: .zero)
            } catch {
                return
            }
            end()
        }
    }
}

extension View {
    /// The prompt giving way to its note in its place (`PromptRow`, `PromptNote`): the row fades
    /// with a slight shrink, and the note fades in just after it, a little grown into its size;
    /// with Reduce Motion, a plain crossfade. Give it to both; `isNote` says which this is.
    public func promptSwap(isNote: Bool, reduceMotion: Bool) -> some View {
        transition(
            reduceMotion
                ? AnyTransition.fade
                : isNote
                ? AnyTransition.opacity.combined(with: .scale(scale: PromptSwap.noteScale))
                .animation(PromptSwap.noteIn)
                : AnyTransition.opacity.combined(with: .scale(scale: PromptSwap.rowScale))
                .animation(PromptSwap.rowOut),
        )
    }
}

/// The swap's timings (`promptSwap(isNote:reduceMotion:)`).
private enum PromptSwap {
    /// The row going: a quick fade as it shrinks to `rowScale`, easing in.
    static let rowOut = Animation.easeIn(duration: rowOutDuration)
    static let rowOutDuration: TimeInterval = 0.22
    static let rowScale = 0.96
    /// The note coming, from `noteScale`, once the row is most of the way gone, easing out.
    static let noteIn = Animation.easeOut(duration: noteInDuration).delay(0.16)
    static let noteInDuration: TimeInterval = 0.3
    static let noteScale = 0.97
}

#Preview {
    VStack(spacing: Spacing.lg) {
        PromptRow("Sync to Apple Health", take: { }, dismiss: { })
        PromptNote("You can enable sync later in Apple Health.", end: { })
    }
    .padding(Spacing.md)
    .frame(maxHeight: .infinity)
    .background(Color.pp(.background))
}
