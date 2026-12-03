import SwiftUI

/// Six dots, two across and three down, in `textTertiary`: the sign that a row moves. SF Symbols
/// has no such grip; `line.3.horizontal`, the system's reorder grip, reads as a menu. Its dots
/// and gaps scale with the text. Decorative: VoiceOver hears nothing of it.
public struct DotGrip: View {
    @ScaledMetric(relativeTo: .body) private var dot = 3.5
    @ScaledMetric(relativeTo: .body) private var gap = 3.0

    public init() { }

    public var body: some View {
        VStack(spacing: gap) {
            ForEach(0 ..< 3, id: \.self) { _ in
                HStack(spacing: gap) {
                    Circle().frame(width: dot, height: dot)
                    Circle().frame(width: dot, height: dot)
                }
            }
        }
        .foregroundStyle(.pp(.textTertiary))
        .accessibilityHidden(true)
    }
}

#Preview {
    DotGrip()
        .padding(Spacing.md)
        .background(Color.pp(.background))
}
