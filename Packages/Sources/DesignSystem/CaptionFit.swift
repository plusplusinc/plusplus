import CoreGraphics

/// Where the Watch's set page puts the heart rate by its caption, from the caption and the heart
/// rate measured. First at the caption line's end, where the caption is one line and leaves `gap`
/// before it, its letters set closer (`closeTracking`) where only that leaves it; then at the end
/// of a wrapped caption's last line, where the heart rate's room after it (`roomy`, a little
/// wider than the heart rate) keeps the caption's height (`alone`); else on the row under the
/// caption. Never a line more. Before that, whether the whole caption fits on one line
/// (`wholeFits`), which decides what of it shows.
public struct CaptionFit: Equatable, Sendable {
    public enum Place: Equatable, Sendable {
        /// At the line's end; `close`, the caption's letters set closer to leave the room.
        case lineEnd(close: Bool)
        /// On the row under the caption.
        case below
    }

    /// The width across the caption's line.
    public var room: CGFloat = 0
    /// The whole caption's width on one line, with any run that fits or goes (" · 2 × 12").
    public var whole: CGFloat = 0
    /// The caption's size on one line, and its width with its letters set closer.
    public var oneLine: CGSize = .zero
    public var oneLineClose: CGFloat = 0
    /// The heart rate's width.
    public var heartRate: CGFloat = 0
    /// The caption's height at the line's width, its letters apart as usual, and with the heart
    /// rate's room after its last line.
    public var alone: CGFloat = 0
    public var roomy: CGFloat = 0

    /// The least space between the caption and the heart rate on its line.
    public static let gap: CGFloat = 4
    /// How much closer the caption's letters set to keep the heart rate on its line: 1.2 pt,
    /// about a sixth of the mono face's advance at 13 pt, its letters still apart. "2 of 3 ·
    /// Left" needs it on the 42 mm and the 40 mm SE.
    public static let closeTracking: CGFloat = -1.2

    public init() { }

    /// Whether the whole caption fits on one line, as its letters are usually set; else the runs
    /// that fit or go are left off, so it never wraps for them. The heart rate's place follows
    /// from the caption as shown.
    public var wholeFits: Bool {
        whole <= room
    }

    public var place: Place {
        if oneLine.width + Self.gap + heartRate <= room {
            return .lineEnd(close: false)
        }
        if oneLineClose + Self.gap + heartRate <= room {
            return .lineEnd(close: true)
        }
        // Heights within half a point are a line the same: they are measured apart.
        let wraps = alone > oneLine.height + 0.5
        if wraps, roomy <= alone + 0.5 {
            return .lineEnd(close: false)
        }
        return .below
    }
}
