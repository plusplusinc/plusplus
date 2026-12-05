import Testing
@testable import DesignSystem

@Suite("A tap past the title does what it does with the keyboard down")
struct TapPastTitleTests {
    /// A touch that ends the title's edit with the keyboard up.
    private func endingEdit() -> TapPastTitle {
        var tap = TapPastTitle()
        tap.keyboardWillShow()
        tap.touchDown(.endingEdit)
        return tap
    }

    @Test("At rest, a tap acts at once; on the title, never")
    func atRest() {
        var tap = TapPastTitle()
        tap.touchDown(.outside)
        let outside = tap.tap()
        tap.touchDown(.onTitle)
        let onTitle = tap.tap()
        #expect(outside)
        #expect(!onTitle)
    }

    @Test("A tap that ends the edit acts only once the keyboard is all the way down")
    func actsOnceKeyboardIsDown() {
        var tap = endingEdit()
        let atTap = tap.tap()
        #expect(!atTap, "It acted with the keyboard still up")
        let atHide = tap.keyboardDidHide()
        let atSecondHide = tap.keyboardDidHide()
        #expect(atHide, "The keyboard went down and the tap never acted")
        #expect(!atSecondHide, "One tap acted twice")
    }

    @Test("A tap that ends the edit with no keyboard up acts at once")
    func actsAtOnceWithNoKeyboard() {
        var tap = TapPastTitle()
        tap.touchDown(.endingEdit)
        let acts = tap.tap()
        #expect(acts)
        #expect(!tap.isWaiting)
    }

    @Test("A tap on the title while editing never acts, even once the keyboard is down")
    func titleTapNeverWaits() {
        var tap = TapPastTitle()
        tap.keyboardWillShow()
        tap.touchDown(.onTitle)
        let atTap = tap.tap()
        let atHide = tap.keyboardDidHide()
        #expect(!atTap)
        #expect(!atHide, "Return after a tap on the title acted for that tap")
    }

    @Test("A new touch drops what an earlier tap left waiting")
    func newTouchDropsWait() {
        for start in [TapPastTitle.Start.onTitle, .outside] {
            var tap = endingEdit()
            _ = tap.tap()
            tap.touchDown(start)
            let atHide = tap.keyboardDidHide()
            #expect(!atHide, "A waiting tap acted after a new touch")
        }
    }

    @Test("A second tap while the keyboard goes down waits for it too")
    func secondTapWaits() {
        // The first touch ended the edit on a place that does not act, as a scroll.
        var tap = endingEdit()
        // The edit has ended, so the next touch has none to end.
        tap.touchDown(.outside)
        let atTap = tap.tap()
        let atHide = tap.keyboardDidHide()
        #expect(!atTap, "It acted with the keyboard still going down")
        #expect(atHide, "The keyboard went down and the tap never acted")
    }
}
