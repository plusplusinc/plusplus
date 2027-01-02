#if os(iOS)
import SwiftUI

/// The names a section often has, over the keyboard while one is typed, in a line that scrolls
/// where they don't fit: a tap on one is `pick`'s. They are a filter's chips, on the screen's own
/// ground, so the list going under them doesn't show between them. It is made for the keyboard's
/// toolbar, which rides the keyboard and insets what is on it: both the chips and the ground go on
/// past that, to the screen's edges.
public struct SectionNameChips: View {
    private let pick: (String) -> Void

    private static let names = ["Warm-up", "Work", "Cooldown", "Finisher"]

    public init(pick: @escaping (String) -> Void) {
        self.pick = pick
    }

    public var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.sm) {
                ForEach(Self.names, id: \.self) { name in
                    Button { pick(name) } label: {
                        Text(name)
                            .fontWeight(.medium)
                            .modifier(FilterCapsule())
                            .frame(minHeight: Touch.minimum)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .background {
            Color.pp(.background)
                .padding(.horizontal, -Spacing.xl)
                // And down to the keyboard, behind its round corners.
                .padding(.bottom, -Spacing.sm)
        }
    }
}

#Preview {
    SectionNameChips { _ in }
        .padding()
        .background(Color.pp(.background))
}
#endif
