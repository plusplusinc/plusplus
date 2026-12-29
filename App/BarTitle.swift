import DesignSystem
import SwiftUI

/// A workout's name, small in the bar. One too long for the room the bar's other items leave wraps
/// to a second line, its two lines about the same length, and shrinks only if two are not enough.
struct BarTitle: View {
    private let name: String
    private let maxWidth: CGFloat?

    /// It asks for no more than `maxWidth`, for the bar to center it.
    init(_ name: String, maxWidth: CGFloat? = nil) {
        self.name = name
        self.maxWidth = maxWidth
    }

    var body: some View {
        BalancedText(name, lineLimit: 2, minimumScaleFactor: 0.65, maxWidth: maxWidth)
            .font(.ppInlineTitle)
    }
}
