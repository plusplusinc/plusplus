import CoreGraphics
import DesignSystem
import Testing

/// Where the Watch's heart rate goes by the set page's caption: beside a one-line caption that
/// leaves room, its letters closer if only that leaves it; at a wrapped caption's last line where
/// it fits; else on the row under it.
@Suite("Caption fit")
struct CaptionFitTests {
    /// A caption `width` wide on one line of 16 pt (15 pt narrower set closer), drawn `alone`
    /// high in 147 pt, beside a heart rate 39.5 pt wide: the 42 mm's numbers.
    private static func fit(
        width: CGFloat,
        alone: CGFloat = 16,
        roomy: CGFloat = 16,
    ) -> CaptionFit {
        var fit = CaptionFit()
        fit.room = 147
        fit.oneLine = CGSize(width: width, height: 16)
        fit.oneLineClose = width - 15
        fit.heartRate = 39.5
        fit.alone = alone
        fit.roomy = roomy
        return fit
    }

    @Test("A one-line caption with room keeps the heart rate beside it, down to the gap")
    func beside() {
        #expect(Self.fit(width: 103.5).place == .lineEnd(close: false))
        #expect(Self.fit(width: 103.5, roomy: 31.5).place == .lineEnd(close: false))
    }

    @Test("Where only closer letters leave the room, they are set closer: \"2 of 3 · Left\"")
    func closer() {
        #expect(Self.fit(width: 104.5).place == .lineEnd(close: true))
        #expect(Self.fit(width: 118.5).place == .lineEnd(close: true))
        #expect(Self.fit(width: 119).place == .below)
    }

    @Test("A caption that fits its line goes by its width, whatever height was measured")
    func closerOverWrapped() {
        // "1 of 3 · Left" with a two-line height, as one measured as drawn after a wrapped
        // caption kept: still set closer, on one line.
        #expect(Self.fit(width: 118.5, alone: 32, roomy: 48).place == .lineEnd(close: true))
    }

    @Test("A wrapped caption takes it at its last line's end where that keeps its height")
    func lastLine() {
        #expect(Self.fit(width: 160, alone: 32, roomy: 31.5).place == .lineEnd(close: false))
        #expect(Self.fit(width: 160, alone: 32, roomy: 48).place == .below)
    }

    @Test("The whole caption fits its line up to the line's width, and not past it")
    func wholeFits() {
        var fit = Self.fit(width: 60)
        fit.whole = 147
        #expect(fit.wholeFits)
        fit.whole = 147.5
        #expect(!fit.wholeFits)
    }

    @Test("A caption filling its one line sends it under")
    func oneLineFull() {
        #expect(Self.fit(width: 145, alone: 16, roomy: 31.5).place == .below)
    }
}
