import SwiftUI

extension View {
    /// Words giving way to other words in their place, as a row's day line going from
    /// "Thursday" to "Today": the old leave upward as the new come up under them, together, on
    /// `.quickChange`, as a counter turns and as the Lock Screen card's words roll
    /// (`rolls(on:reduceMotion:)` there), whatever the change around them animates on; their
    /// color goes with them. Put it on the words inside a container that holds both while they
    /// pass, such as a `ZStack`. With `reduceMotion`, the two crossfade on `.fade`.
    ///
    /// A method on the words themselves, not a `ViewModifier`: a modifier's `content` is the
    /// current content, so the going copy drew the new words.
    public func rollsWords(on key: some Hashable, reduceMotion: Bool) -> some View {
        id(key)
            .transition(
                reduceMotion
                    ? .opacity.animation(.fade)
                    : .push(from: .bottom).animation(.quickChange),
            )
    }
}

#Preview {
    struct Rolling: View {
        @State private var isToday = false

        var body: some View {
            ZStack(alignment: .leading) {
                Text(isToday ? "Today" : "Thursday")
                    .font(.ppRowDetail)
                    .foregroundStyle(.pp(isToday ? .accent : .textSecondary))
                    .rollsWords(on: isToday, reduceMotion: false)
            }
            .padding()
            .onTapGesture { withAnimation(.quickChange) { isToday.toggle() } }
        }
    }
    return Rolling()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.pp(.background))
}
