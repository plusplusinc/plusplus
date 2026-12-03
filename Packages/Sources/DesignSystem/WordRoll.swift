import SwiftUI

extension View {
    /// A text turning to a new reading in its place, as a counter does: the characters the two
    /// readings share stay where they are, and only the ones that change roll, on `.roll`,
    /// whatever curve the change around them animates on; the text's color goes with them. The
    /// set's number on the workout screen ("Set 1 of 3" to "Set 2 of 3") and a Routine row's day
    /// line ("Thursday" to "Today") both turn through here, so they turn alike. With `number`,
    /// the changing characters roll the way it went, up or down. Put it on one `Text` whose
    /// string changes. It rolls only inside an animated change: one made at once lands at once.
    /// With `reduceMotion`, the readings crossfade on `.fade`.
    public func rollsCharacters(
        on reading: some Equatable,
        number: Double? = nil,
        reduceMotion: Bool,
    ) -> some View {
        contentTransition(
            reduceMotion ? .opacity : number.map { .numericText(value: $0) } ?? .numericText(),
        )
        .transaction(value: reading) {
            if $0.animation != nil {
                $0.animation = reduceMotion ? .fade : .roll
            }
        }
    }
}

#Preview {
    struct Rolling: View {
        @State private var step = 0
        private let days = ["Thursday", "Today", "Tomorrow", "Next Tuesday", "Tuesday, Dec 15"]

        var body: some View {
            Text(days[step % days.count])
                .font(.ppRowDetail)
                .foregroundStyle(.pp(step % days.count == 1 ? .accent : .textSecondary))
                .rollsCharacters(on: step, reduceMotion: false)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .contentShape(.rect)
                .onTapGesture { withAnimation(.quickChange) { step += 1 } }
        }
    }
    return Rolling()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.pp(.background))
}
