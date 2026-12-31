import SwiftUI

/// The line between two parts of one card, as a grouped list's: two pixels thick.
public struct CardSeparator: View {
    @Environment(\.displayScale) private var displayScale

    public init() { }

    public var body: some View {
        Rectangle()
            .fill(.pp(.separator))
            .frame(height: 2 / displayScale)
    }
}

#Preview {
    CardSeparator()
        .padding()
        .background(Color.pp(.surface))
}
