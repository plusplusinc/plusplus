import SwiftUI

/// The value of a row whose sets can differ, on one line, each number and the words around it
/// apart: "35.0", ", ", "41.5", ", ", "45.0", " lb/side". Pieces are told apart from the end,
/// where the row holds its value, so the last number and its unit stay put and each number
/// changes in its own place. As one number becomes one a set, the last rolls to its set's and
/// the others open to its left, nearest first; back again, they go and it rolls alone.
struct PiecedValue: View {
    let text: String

    struct Piece: Identifiable {
        enum Kind: Hashable {
            /// A number, by how many follow it in its entry, or by its unit of time, so "1m"
            /// stays as "0s" joins it, and how many more of that unit follow, as in the first
            /// end of the range "0m 25s–1m 0s".
            case number(Int)
            case time(Character, Int)
            case words(Int)
            case unit
            case comma
        }

        let id: Kind
        let digits: String
        let words: String
    }

    /// A set's number, by how many entries follow it, with the comma after it.
    struct Entry: Identifiable {
        let id: Int
        let pieces: [Piece]
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Self.entries(of: text)) { entry in
                HStack(spacing: 0) {
                    ForEach(entry.pieces) { piece in
                        view(of: piece)
                            .transition(Self.pieceTransition)
                    }
                }
                .transition(Self.entryTransition(entry.id))
            }
        }
        .lineLimit(1)
    }

    private func view(of piece: Piece) -> some View {
        HStack(spacing: 0) {
            if !piece.digits.isEmpty {
                ValueText(
                    text: piece.digits,
                    number: Double(piece.digits.replacing(",", with: ".")),
                )
                // Only the trailing side clips, as `RulerValue`'s numbers do.
                .mask(Rectangle().padding([.vertical, .leading], -Spacing.xl))
            }
            if !piece.words.isEmpty {
                ValueText(text: piece.words, number: nil)
            }
        }
        // A number and its unit move as one: "1m" came apart as "0s" joined it.
        .geometryGroup()
    }

    /// A piece of an entry that stays, "0m" as the row opens and closes: it comes once the ones
    /// beside it have made its room, and goes before they close it.
    private static var pieceTransition: AnyTransition {
        .asymmetric(
            insertion: .opacity.animation(RulerValue.pieceArrival),
            removal: .opacity.animation(nil),
        )
    }

    private static func entryTransition(_ place: Int) -> AnyTransition {
        .asymmetric(
            insertion: AnyTransition(RollIn())
                .animation(.railChange.delay(Motion.keyStrike * Double(place))),
            removal: AnyTransition(RollIn()).animation(.quickChange),
        )
    }

    private static let number = /\d+(?:[.,]\d+)?/

    static func entries(of text: String) -> [Entry] {
        let entries = text.components(separatedBy: ", ")
        return entries.enumerated().map { index, entry in
            let place = entries.count - 1 - index
            let comma = Piece(id: .comma, digits: "", words: ", ")
            return Entry(id: place, pieces: pieces(of: entry) + (place > 0 ? [comma] : []))
        }
    }

    private static func pieces(of entry: String) -> [Piece] {
        let numbers = entry.ranges(of: number)
        guard let first = numbers.first else {
            return [Piece(id: .unit, digits: "", words: entry)]
        }
        var pieces: [Piece] = []
        if first.lowerBound > entry.startIndex {
            pieces.append(Piece(
                id: .words(numbers.count),
                digits: "",
                words: String(entry[..<first.lowerBound]),
            ))
        }
        for (index, range) in numbers.enumerated() {
            let isLast = index == numbers.count - 1
            let end = isLast ? entry.endIndex : numbers[index + 1].lowerBound
            var words = entry[range.upperBound ..< end]
            var kind = Piece.Kind.number(numbers.count - 1 - index)
            var unit = ""
            if let letter = words.first, "hms".contains(letter),
               words.dropFirst().first.map({ $0.isWhitespace }) ?? true
            {
                kind = .time(letter, entry[range.upperBound...].count { $0 == letter } - 1)
                unit = isLast ? String(letter) : String(words)
                words = isLast ? words.dropFirst() : ""
            } else if !isLast {
                unit = String(words)
                words = ""
            }
            pieces.append(Piece(
                id: kind,
                digits: String(entry[range]),
                words: unit,
            ))
            if !words.isEmpty {
                pieces.append(Piece(
                    id: .unit,
                    digits: "",
                    words: String(words),
                ))
            }
        }
        return pieces
    }
}

/// A piece rolling in from under the line and out the same way, as a digit does.
private struct RollIn: Transition {
    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .opacity(phase.isIdentity ? 1 : 0)
            .blur(radius: phase.isIdentity ? 0 : Spacing.xxs)
            .offset(y: phase.isIdentity ? 0 : Spacing.sm)
    }
}

#Preview {
    @Previewable @State var isVariable = false
    VStack(alignment: .trailing) {
        PiecedValue(text: isVariable ? "35.0, 41.5, 45.0 lb/side" : "20.0 lb/side")
        PiecedValue(text: isVariable ? "1m 0s, 0m 45s" : "1m 0s")
        Button("Switch") { withAnimation(.roll) { isVariable.toggle() } }
    }
    .padding()
    .background(Color.pp(.background))
}
