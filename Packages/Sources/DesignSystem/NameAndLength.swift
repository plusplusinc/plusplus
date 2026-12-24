import SwiftUI

/// A workout's name with its length, "35 min", trailing on the name's first line: the name
/// wraps short of the length, never under it. A row on the Workouts list and the top of the
/// workout screen both draw it. At the accessibility sizes the length goes under the name.
///
/// With `keepsRoom` the length's room, as wide as two digits' at least, is laid out with no
/// length too, so a name that can change its length on screen never rewraps as it comes, goes,
/// or gains a digit; stacked, no room is kept, as nothing shares the name's line.
public struct NameAndLength<Name: View>: View {
    private let length: String?
    private let keepsRoom: Bool
    private let name: Name
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(length: String?, keepsRoom: Bool = false, @ViewBuilder name: () -> Name) {
        self.length = length
        self.keepsRoom = keepsRoom
        self.name = name()
    }

    public var body: some View {
        // One layout changing, not two views, so a name being edited keeps its field.
        layout {
            name
            let hasRoom = keepsRoom && !isStacked
            if length != nil || hasRoom {
                ZStack(alignment: Self.lengthAlignment) {
                    if hasRoom {
                        LengthText(Self.room).hidden()
                    }
                    length.map { LengthText($0).transition(.opacity) }
                }
                .fixedSize()
                .animation(.fade, value: length == nil)
            }
        }
    }

    private static var lengthAlignment: Alignment {
        Alignment(horizontal: .trailing, vertical: .firstTextBaseline)
    }

    private var isStacked: Bool {
        dynamicTypeSize.isAccessibilitySize
    }

    private var layout: AnyLayout {
        isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.md))
    }

    /// As wide as any length of two digits, SF Mono's digits being one width.
    private static var room: String {
        "00 min"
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
            NameAndLength(length: length, keepsRoom: true) {
                Text("Full body with shoulder warm-up")
                    .ppScreenTitleFont()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
    .padding(Spacing.md)
}
