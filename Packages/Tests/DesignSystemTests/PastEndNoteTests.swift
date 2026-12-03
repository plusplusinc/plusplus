import Testing
@testable import DesignSystem

/// Which words a new pull past a list's end shows (`PastEndNote.pick`): any of them, never the
/// last pull's again.
struct PastEndNoteTests {
    /// The same numbers every run, so a pick's test fails the same way each time.
    private struct Seeded: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            // SplitMix64.
            state &+= 0x9E37_79B9_7F4A_7C15
            var mixed = state
            mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
            return mixed ^ (mixed >> 31)
        }
    }

    @Test("Pull after pull, the words never repeat the last, and every one of them comes up")
    func neverTwiceInARow() {
        var generator = Seeded(state: 7)
        var last: Int?
        var seen: Set<Int> = []
        for _ in 0 ..< 200 {
            let picked = PastEndNote.pick(among: 7, after: last, using: &generator)
            #expect((0 ..< 7).contains(picked))
            #expect(picked != last)
            seen.insert(picked)
            last = picked
        }
        #expect(seen == Set(0 ..< 7))
    }

    @Test("The first pull may show any of the words")
    func firstPull() {
        var generator = Seeded(state: 1)
        let firsts = Set((0 ..< 100).map { _ in
            PastEndNote.pick(among: 6, after: nil, using: &generator)
        })
        #expect(firsts == Set(0 ..< 6))
    }

    @Test("With one phrase, it shows every pull; a last pick past a shorter list is no bar")
    func fewWords() {
        var generator = Seeded(state: 3)
        #expect(PastEndNote.pick(among: 1, after: 0, using: &generator) == 0)
        // Shuffle turned off between pulls: its phrase, the seventh, is gone.
        let picked = PastEndNote.pick(among: 6, after: 6, using: &generator)
        #expect((0 ..< 6).contains(picked))
    }
}
