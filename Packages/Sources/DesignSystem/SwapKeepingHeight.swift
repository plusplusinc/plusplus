import SwiftUI

/// One of two views, both laid out, the other clear, so what holds it keeps the taller one's
/// height as they swap: nothing under it moves. Only the one showing is in the accessibility
/// tree, at its own size; the exercise sheet's rest footer says what Auto does through it.
public struct SwapKeepingHeight<First: View, Second: View>: View {
    private let showsFirst: Bool
    private let first: First
    private let second: Second

    public init(
        showsFirst: Bool,
        @ViewBuilder first: () -> First,
        @ViewBuilder second: () -> Second,
    ) {
        self.showsFirst = showsFirst
        self.first = first()
        self.second = second()
    }

    public var body: some View {
        ZStack(alignment: .topLeading) {
            first
                .opacity(showsFirst ? 1 : 0)
                .accessibilityShown(showsFirst)
            second
                .opacity(showsFirst ? 0 : 1)
                .accessibilityShown(!showsFirst)
        }
    }
}

#Preview {
    @Previewable @State var showsFirst = true
    VStack(alignment: .leading) {
        SwapKeepingHeight(showsFirst: showsFirst) {
            Text(verbatim: "Short")
        } second: {
            Text(verbatim: "A longer line that wraps onto a second one at this width.")
        }
        .frame(width: 200, alignment: .leading)
        Button("Swap") { showsFirst.toggle() }
    }
}
