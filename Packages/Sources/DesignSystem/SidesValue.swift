import SwiftUI

/// One side's value in a row's header: its letter, and what it reads, nil where that side was
/// never logged.
public struct SideValue: Equatable, Identifiable, Sendable {
    public let letter: String
    let value: String?

    public var id: String {
        letter
    }

    public init(letter: String, value: String?) {
        self.letter = letter
        self.value = value
    }
}

/// A row's value as a set's two sides, "L 8  R 6": the letters gray, as by the sides' own lines
/// (`StepLine`), each nearer its number than the other side is. At the accessibility sizes, one
/// over the other.
struct SidesValue: View {
    let sides: [SideValue]

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Spacing.md))
        layout {
            ForEach(sides) { side in
                HStack(spacing: Spacing.sm) {
                    gray(side.letter)
                    if let value = side.value {
                        if reduceMotion {
                            ValueText(text: value, number: nil)
                        } else {
                            PiecedValue(text: value)
                        }
                    } else {
                        gray("–")
                    }
                }
            }
        }
        .lineLimit(1)
    }

    private func gray(_ text: String) -> some View {
        Text(text)
            .font(.ppRowTitle)
            .foregroundStyle(.pp(.textSecondary))
    }
}

#Preview {
    VStack(alignment: .trailing, spacing: Spacing.md) {
        SidesValue(sides: [.init(letter: "L", value: "8"), .init(letter: "R", value: "6")])
        SidesValue(sides: [.init(letter: "L", value: "30"), .init(letter: "R", value: "27.5 lb")])
        SidesValue(sides: [.init(letter: "L", value: "1m 0s"), .init(letter: "R", value: nil)])
    }
    .environment(\.isValueDone, true)
    .padding(Spacing.md)
}
