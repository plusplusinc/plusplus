import SwiftUI

extension View {
    /// Words giving way to other words in their place, as a Routine row's day line going from
    /// "Thursday" to "Today": the old leave upward as the new come up under them, whole and
    /// together, on `.roll`, the pace a number's digit turns at (`rollsCharacters(on:)`),
    /// whatever the change around them animates on; their color goes with them. Whole, not a
    /// character at a time: letters differ in width, so the ones two words share slid sideways
    /// as the rest turned, and the word read as a jumble mid-way (2026-12-03). Put it on the
    /// words inside a container that holds both while they pass, such as a `ZStack`. With
    /// `reduceMotion`, the two crossfade on `.fade`.
    ///
    /// A method on the words themselves, not a `ViewModifier`: a modifier's `content` is the
    /// current content, so the going copy drew the new words.
    public func rollsWords(on key: some Hashable, reduceMotion: Bool) -> some View {
        id(key)
            .transition(
                reduceMotion
                    ? .opacity.animation(.fade)
                    : .push(from: .bottom).animation(.roll),
            )
    }

    /// A number turning to a new one in its place, as a counter does: the characters the two
    /// readings share stay where they are, and only the ones that change roll, on `.roll`,
    /// whatever curve the change around them animates on, as the set's number on the workout
    /// screen ("Set 1 of 3" to "Set 2 of 3"). With `number`,
    /// the changing characters roll the way it went, up or down. Put it on one `Text` whose
    /// string changes. It rolls only inside an animated change: one made at once lands at once.
    /// With `reduceMotion`, the readings crossfade on `.fade`. Words roll whole
    /// (`rollsWords(on:)`).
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
            VStack(alignment: .leading) {
                ZStack(alignment: .leading) {
                    Text(days[step % days.count])
                        .foregroundStyle(.pp(step % days.count == 1 ? .accent : .textSecondary))
                        .rollsWords(on: step, reduceMotion: false)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .clipped()
                Text("Set \(step % 3 + 1) of 3")
                    .monospacedDigit()
                    .foregroundStyle(.pp(.textSecondary))
                    .rollsCharacters(on: step, number: Double(step % 3), reduceMotion: false)
            }
            .font(.ppRowDetail)
            .padding()
            .contentShape(.rect)
            .onTapGesture { withAnimation(.quickChange) { step += 1 } }
        }
    }
    return Rolling()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.pp(.background))
}
