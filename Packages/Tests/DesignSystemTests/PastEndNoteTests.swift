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

    private static let seven = (1 ... 7).map { "phrase \($0)" }

    @Test("Pull after pull, the words never repeat the last, and every one of them comes up")
    func neverTwiceInARow() {
        var generator = Seeded(state: 7)
        var last: String?
        var seen: Set<String> = []
        for _ in 0 ..< 200 {
            let picked = PastEndNote.pick(among: Self.seven, after: last, using: &generator)
            #expect(picked.map(Self.seven.contains) == true)
            #expect(picked != last)
            if let picked {
                seen.insert(picked)
            }
            last = picked
        }
        #expect(seen == Set(Self.seven))
    }

    @Test("The first pull may show any of the words")
    func firstPull() {
        var generator = Seeded(state: 1)
        let six = Array(Self.seven.prefix(6))
        let firsts = Set((0 ..< 100).compactMap { _ in
            PastEndNote.pick(among: six, after: nil, using: &generator)
        })
        #expect(firsts == Set(six))
    }

    @Test("With one phrase, it shows every pull; a last pick no longer listed is no bar")
    func fewWords() {
        var generator = Seeded(state: 3)
        #expect(PastEndNote.pick(among: ["++"], after: "++", using: &generator) == "++")
        #expect(PastEndNote.pick(among: [], after: nil, using: &generator) == nil)
        // Shuffle turned off between pulls: its phrase, the seventh, is gone.
        let six = Array(Self.seven.prefix(6))
        let picked = PastEndNote.pick(among: six, after: Self.seven[6], using: &generator)
        #expect(picked.map(six.contains) == true)
    }
}
