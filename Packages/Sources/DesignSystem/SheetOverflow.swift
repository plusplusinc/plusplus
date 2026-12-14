import CoreGraphics

/// Whether a filter's sheet (`FilterSheetFrame`) offers full height: once its content is seen
/// not to fit at half height, and from then on while the content stays that tall.
///
/// The sheet's room grows under a finger dragging it up, before its detent says it left half
/// height, so content that fits at full height reads as fitting "at half height" mid-drag.
/// Taking full height away then pulled the sheet back down under the finger, at the text sizes
/// where the chips overflow half height by a row or two. Only content of another height, as at
/// a new text size, is measured afresh.
struct SheetOverflow: Equatable {
    struct Reading: Equatable {
        var content: CGFloat
        var room: CGFloat
    }

    /// The height of the content that didn't fit at half height.
    private var overflowing: CGFloat?

    var offersLarge: Bool {
        overflowing != nil
    }

    mutating func read(_ reading: Reading, atMedium: Bool) {
        if let overflowing, abs(overflowing - reading.content) > 1 {
            self.overflowing = nil
        }
        if atMedium, overflowing == nil, reading.content > reading.room + 1 {
            overflowing = reading.content
        }
    }
}
