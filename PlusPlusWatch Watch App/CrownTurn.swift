import DesignSystem
import SwiftUI
import WorkoutStore

/// The number of the current set the crown has: tapped on the set page, outlined there, and
/// changed a step a detent (`LiveWorkout.turning(_:of:by:)`) until it is let go: tapped again,
/// a tap anywhere else, its set logged on either device, another page, the wrist down, or
/// `CrownTurn.quiet` with no turn. With none taken, nothing on the page has the crown.
struct TakenNumber: Equatable {
    let set: PlannedSet
    let part: PlanPart
}

/// How the set page's numbers are taken and turned; by default none can be.
struct NumberTurning {
    var taken: Binding<TakenNumber?> = .constant(nil)
    /// The steps a number has left, down to up.
    var range: (PlanPart) -> ClosedRange<Int> = { _ in 0 ... 0 }
    var turn: (PlanPart, Int) -> Void = { _, _ in }

    /// The part `face` shows taken: nil once its set is no longer up.
    func part(on face: WatchFace) -> PlanPart? {
        guard let taken = taken.wrappedValue, taken.set == face.set,
              face.turns.contains(taken.part)
        else { return nil }
        return taken.part
    }

    /// A tap on `part`: takes it, or lets it go where it is the one taken.
    func tap(_ part: PlanPart, on face: WatchFace) {
        let isTaken = self.part(on: face) == part
        taken.wrappedValue = isTaken ? nil : face.set.map { TakenNumber(set: $0, part: part) }
    }

    func letGo() {
        taken.wrappedValue = nil
    }
}

/// The page of a number that can be taken: gives it the crown while it is, and lets it go at a
/// tap anywhere nothing else takes, or once its set is no longer up.
struct CrownPage: ViewModifier {
    let face: WatchFace
    let turning: NumberTurning

    func body(content: Content) -> some View {
        let taken = turning.part(on: face)
        content
            .contentShape(Rectangle())
            .gesture(TapGesture().onEnded(turning.letGo), isEnabled: taken != nil)
            // Its number is not still taken should the set come back.
            .onChange(of: face.set) { turning.letGo() }
            .background {
                if let taken {
                    CrownTurn(
                        range: turning.range(taken),
                        turn: { turning.turn(taken, $0) },
                        letGo: turning.letGo,
                    )
                    // The crown's place is a number's own.
                    .id(taken)
                }
            }
    }
}

/// Draws nothing, and has the crown while it is on the page, which is while a number is taken: a
/// view of its own, so the crown stays with the number as the figures are laid out again at
/// another size, and is nobody's once it goes. A detent is a step (`CrownMarks`), clicked by the
/// system, and the range is the steps the number has left, so the crown stops where the number
/// does.
struct CrownTurn: View {
    let range: ClosedRange<Int>
    let turn: (Int) -> Void
    let letGo: () -> Void
    /// Where the crown stands, in steps from where it was as the number was taken.
    @State private var position = 0.0
    @FocusState private var isFocused: Bool

    /// How long a number stays taken with no turn: long enough to look at it and go on.
    static let quiet = Duration.seconds(5)

    var body: some View {
        Color.clear
            .focusable()
            .focused($isFocused)
            // The figure's own outline says it.
            .focusEffectDisabled()
            .digitalCrownRotation(
                detent: Binding { position } set: { turned(to: $0) },
                from: position + Double(range.lowerBound),
                through: position + Double(range.upperBound),
                by: 1,
                // The most turn for a detent, so a brush of the crown changes nothing.
                sensitivity: .low,
            )
            .accessibilityHidden(true)
            .onAppear { isFocused = true }
            .task(id: position) {
                guard await (try? Task.sleep(for: Self.quiet)) != nil else { return }
                letGo()
            }
    }

    private func turned(to position: Double) {
        let steps = Int((position - self.position).rounded())
        guard steps != 0 else { return }
        self.position = position
        turn(steps)
    }
}

/// A figure on the set page: one VoiceOver stop, its number and words together, "35 pounds per
/// side", rather than a stop each for "35", "lb", and "/side". One that turns (`part`) is tapped
/// to take the crown, over at least 44 points of height, and outlined while it has it; VoiceOver
/// steps it with a swipe up or down, taken or not.
struct FigureTouch: ViewModifier {
    let spoken: String
    let part: PlanPart?
    /// What `part` is called (`WatchFace.turnNames`).
    let name: String
    let isTaken: Bool
    let tap: (PlanPart) -> Void
    let step: (PlanPart, Int) -> Void

    /// From the figure to its outline: half the gap between two figures.
    private static let outset: CGFloat = 6

    func body(content: Content) -> some View {
        let figure = content.accessibilityElement(children: .ignore)
        if let part {
            figure
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.key)
                        .strokeBorder(Color.pp(.accent), lineWidth: 2)
                        .padding(.horizontal, -Self.outset)
                        // Clear of the caption and the key on the 40 mm.
                        .padding(.vertical, 1 - Self.outset)
                        .opacity(isTaken ? 1 : 0)
                        .watchAnimation(WatchMotion.change, value: isTaken)
                }
                .contentShape(TouchRoom(sides: Self.outset))
                .onTapGesture { tap(part) }
                .accessibilityLabel(Text(verbatim: name))
                .accessibilityValue(Text(verbatim: spoken))
                .accessibilityAddTraits(isTaken ? [.isButton, .isSelected] : .isButton)
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: step(part, 1)
                    case .decrement: step(part, -1)
                    @unknown default: break
                    }
                }
        } else {
            figure.accessibilityLabel(Text(verbatim: spoken))
        }
    }

    /// The figure's frame, `sides` wider on each side and 44 points high or more: a figure's
    /// frame is its digits' own height.
    private nonisolated struct TouchRoom: Shape {
        let sides: CGFloat

        func path(in rect: CGRect) -> Path {
            Path(rect.insetBy(dx: -sides, dy: min(-sides, (rect.height - 44) / 2)))
        }
    }
}
