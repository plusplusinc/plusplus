import SwiftUI

/// The lines behind a `LiveHeartRateChart` at round heart rates, hairlines as a list's rows have,
/// each
/// with its number centered on it in a column at the trailing edge that nothing is drawn over. As
/// the chart shrinks they go with it, and where two numbers would touch only the outer ones stay.
struct HeartRateGrid: View {
    let lines: [HeartRateTrace.Line]
    let insets: EdgeInsets
    /// A digit's height with a little room, as large as the text size makes it.
    let digit: CGFloat

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        GeometryReader { proxy in
            let room = CGRect(origin: .zero, size: proxy.size).inset(by: insets)
            let numbered = Self.numbered(lines.map(\.level), height: room.height, digit: digit)
            ForEach(Array(lines.enumerated()), id: \.element.number) { index, line in
                let y = room.maxY - line.level * room.height
                Rectangle()
                    .fill(
                        contrast == .increased ? AnyShapeStyle(.pp(.rail))
                            : AnyShapeStyle(.separator),
                    )
                    .frame(width: room.width, height: 1)
                    .position(x: room.midX, y: y)
                Text(line.number)
                    .font(.ppCaptionNumber)
                    .foregroundStyle(.pp(.textSecondary))
                    .fixedSize()
                    .frame(width: insets.trailing, alignment: .trailing)
                    .position(x: proxy.size.width - insets.trailing / 2, y: y)
                    .animation(.fade) { $0.opacity(numbered.contains(index) ? 1 : 0) }
            }
        }
    }

    /// Which of the lines at `levels`, lowest first, have room for their numbers: all, or the
    /// outer two where any would touch the next.
    nonisolated static func numbered(
        _ levels: [Double],
        height: CGFloat,
        digit: CGFloat,
    ) -> [Int] {
        let isClear = zip(levels, levels.dropFirst()).allSatisfy { ($1 - $0) * height >= digit }
        return isClear || levels.count < 3 ? Array(levels.indices) : [0, levels.count - 1]
    }
}
