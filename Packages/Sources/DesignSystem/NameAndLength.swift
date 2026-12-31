import SwiftUI

/// A workout's name on the Workouts list with its length, "35 min", trailing on the name's first
/// line: the name wraps short of the length, never under it. At the accessibility sizes a row puts
/// the length further down, with the rest of its shape, and draws `LengthText` itself.
///
/// The length has at least two digits' room, so names wrap alike beside "5 min" and "10 min". With
/// no length, the name has the whole width.
struct NameAndLength<Name: View>: View {
    private let length: String?
    private let name: Name

    init(length: String?, @ViewBuilder name: () -> Name) {
        self.length = length
        self.name = name()
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
            name
            if let length {
                ZStack(alignment: Alignment(horizontal: .trailing, vertical: .firstTextBaseline)) {
                    LengthText(Self.room).hidden()
                    LengthText(length)
                }
                .fixedSize()
                .transition(.opacity.animation(.fade))
            }
        }
    }

    /// As wide as any length of two digits, SF Mono's digits being one width.
    private static var room: String {
        "00 min"
    }
}

/// A workout's name in a list, wrapping unless told not to.
struct WorkoutNameText: View {
    private let name: String

    init(_ name: String) {
        self.name = name
    }

    var body: some View {
        Text(name)
            .font(.ppWorkoutName)
            .foregroundStyle(.pp(.textPrimary))
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A workout's length, "35 min": the size of its name in a list, unweighted, its number in SF
/// Mono.
struct LengthText: View {
    private let length: String

    init(_ length: String) {
        self.length = length
    }

    var body: some View {
        Text(AttributedString.monoNumbers(length, font: .ppWorkoutLengthNumber))
            .font(.ppWorkoutLength)
            .foregroundStyle(.pp(.textPrimary))
    }
}

#Preview {
    VStack(alignment: .leading, spacing: Spacing.lg) {
        ForEach(["35 min", "105 min", nil], id: \.self) { length in
            NameAndLength(length: length) {
                Text("Full body with shoulder warm-up")
                    .ppScreenTitleFont()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
    .padding(Spacing.md)
}
