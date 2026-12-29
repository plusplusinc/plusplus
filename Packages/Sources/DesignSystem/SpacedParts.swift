/// A line's parts, "3 × 10 reps" and "50 lb", set apart by space alone: no dot or other mark
/// between them, anywhere in the app (Dave, 2026-12-29).
public nonisolated enum SpacedParts {
    /// An em space: about four of the line's own spaces, so it never reads as one of them, and it
    /// grows with the type.
    private static let gap = "\u{2003}"

    /// The line, or nil for no parts. Each part is kept whole, so a long line wraps between two,
    /// the gap going with the line's end; stacked, at the accessibility sizes, a part to a line.
    public static func text(_ parts: [String], stacked: Bool) -> String? {
        guard !parts.isEmpty else { return nil }
        guard !stacked else { return parts.joined(separator: "\n") }
        return parts
            .map { $0.replacingOccurrences(of: " ", with: noBreakSpace) }
            .joined(separator: gap)
    }
}
