import SwiftUI

extension View {
    /// A card a tap adds among others in a stack, as Routine's Add subroutine does, on its way in
    /// (`RowArrival`): while `isArriving` it takes no room and draws nothing; let go, its room
    /// opens, pushing what is below down as far on every frame, as it fades in, both on the
    /// change's own animation. With Reduce Motion its room is there at once and it fades in on
    /// `.fade`. In place, it isn't clipped: a row held on it can be dragged past its edges.
    public func arrivesAsCard(isArriving: Bool) -> some View {
        modifier(CardArrival(isArriving: isArriving))
    }
}

private struct CardArrival: ViewModifier {
    let isArriving: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        OpeningSpace(progress: isArriving ? 0 : 1) {
            content
                .opacity(isArriving ? 0 : 1)
                .transaction(value: isArriving) { transaction in
                    if reduceMotion {
                        transaction.animation = .fade
                    }
                }
                .clipShape(OpenRoom(openness: isArriving ? 0 : 1))
        }
        .accessibilityHidden(isArriving)
        .transaction(value: isArriving) { transaction in
            if reduceMotion {
                transaction.animation = nil
            }
        }
    }
}
