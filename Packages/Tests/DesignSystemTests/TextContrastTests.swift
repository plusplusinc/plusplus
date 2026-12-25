import SwiftUI
import Testing
@testable import ColorTokens
@testable import DesignSystem

/// Words read at WCAG 2's 4.5:1 on the ground they are drawn on, in every look: Light, Dark, and
/// Void on the screen and on a sheet. Each pair names the words' own color as their view draws
/// them, so a view moved to a fainter token fails here, as does a token made fainter. In Light,
/// "No exercises" once read at 1.8:1, "Add a note" at 3.0, "Today" at 3.6, and "Done today" at
/// 4.2, with every snapshot matching.
@Suite("Text contrast")
nonisolated struct TextContrastTests {
    struct Look: CustomTestStringConvertible, Sendable {
        let name: String
        let scheme: ColorScheme
        let isVoid: Bool
        let onSheet: Bool
        var contrast = ColorSchemeContrast.standard

        var testDescription: String {
            name
        }

        func color(_ token: ColorToken) -> Color.Resolved {
            var environment = EnvironmentValues()
            environment.colorScheme = scheme
            environment.isVoid = isVoid
            environment.isOnSheet = onSheet
            environment._colorSchemeContrast = contrast
            return TokenColor(token: token).resolve(in: environment)
        }
    }

    static let looks = [
        Look(name: "Light", scheme: .light, isVoid: false, onSheet: false),
        Look(name: "Dark", scheme: .dark, isVoid: false, onSheet: false),
        Look(name: "Void", scheme: .dark, isVoid: true, onSheet: false),
        Look(name: "Void, on a sheet", scheme: .dark, isVoid: true, onSheet: true),
    ]

    /// Words, their color, and their ground.
    private struct Pair {
        let words: String
        let drawn: ColorToken
        let ground: ColorToken
    }

    @MainActor private static let pairs: [Pair] = {
        var pairs = [
            Pair(words: "M, a day off", drawn: DayToggles.offInk, ground: .pill),
            Pair(words: "No exercises", drawn: EmptyNote.ink, ground: .background),
            Pair(words: "Add a note", drawn: NoteCard.ink, ground: .surface),
            Pair(words: "6 reps, under plan", drawn: PlanStanding.less.color, ground: .well),
            Pair(words: "8 reps, as planned", drawn: PlanStanding.same.color, ground: .well),
            Pair(
                words: "Not scheduled",
                drawn: WorkoutRow.Next.notScheduled.color,
                ground: .background,
            ),
        ]
        // The workout's day capsule and the note's sheet are iOS's alone, so the simulator run
        // holds them.
        #if os(iOS)
        pairs += [
            Pair(words: "Today", drawn: NextMenu.color(of: .up("Today")), ground: .pill),
            Pair(words: "Done today", drawn: NextMenu.color(of: .doneToday), ground: .pill),
            Pair(words: "Add a note, in its sheet", drawn: NoteCard.ink, ground: .background),
        ]
        #endif
        return pairs
    }()

    @Test("The faintest words read at 4.5:1 on their ground", arguments: looks)
    @MainActor func wordsRead(look: Look) {
        // The green of thin things is under the ratio on Light's grounds, the maintainer's choice;
        // `ControlContrastTests` holds it to that, and to more with Increase Contrast on.
        for pair in Self.pairs where !(pair.drawn == .accentThin && look.scheme == .light) {
            let ratio = wcagContrast(look.color(pair.drawn), look.color(pair.ground))
            #expect(
                ratio >= 4.5,
                """
                \(look.name): "\(pair.words)", \(pair.drawn) on \(pair.ground), is \
                \(String(format: "%.2f", ratio)):1
                """,
            )
        }
    }

    /// A finished exercise's details once read at 3.4:1 on white. Light only: in the dark looks
    /// they keep the rail's gray, at about 3.9:1, which `VoidTests` holds in Void. Routine's words
    /// past its ends share the gray, on `well`, a step off white, so they come out a little under
    /// 4.5:1: seen only while the list is pulled, they are held to where they are, 4.2:1.
    @Test("In Light, a finished exercise's details read at 4.5:1, Routine's end words at 4.2:1")
    @MainActor func quietWordsRead() {
        let light = Self.looks[0]
        let details = wcagContrast(light.color(RowLabel.doneDetailInk), light.color(.background))
        #expect(details >= 4.5)
        let words = wcagContrast(light.color(PastEndNote.ink), light.color(.well))
        #expect(words >= 4.2)
    }
}
