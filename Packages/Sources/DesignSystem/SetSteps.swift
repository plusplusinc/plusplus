import SwiftUI

/// Whether a `ValueRow`'s value is one number for every set or each set's own, and, for each set,
/// its line: its name, then its number between its own − and + keys. The choice sits over the
/// row's keys, which the lines take the place of (`SetStepLines`). A finished exercise done a side
/// at a time can have a set's two sides differ too: the set's name is then a menu, "One number" or
/// "Left and right", which gives that set two lines, "L" and "R".
public struct SetSteps {
    /// A number between its keys: a set's, or one side's.
    public struct Number {
        /// The side it is of, its letter by its keys and its name for VoiceOver.
        public struct Side: Equatable {
            let letter: String
            let name: String

            public init(letter: String, name: String) {
                self.letter = letter
                self.name = name
            }
        }

        let side: Side?
        /// Nil for a side never logged: a dash, with no keys.
        let value: String?
        let number: Double
        let spokenValue: String
        let canDecrease: Bool
        let canIncrease: Bool
        let ruler: ValueRuler?

        public init(
            side: Side? = nil,
            value: String,
            number: Double,
            spokenValue: String,
            canDecrease: Bool,
            canIncrease: Bool,
            ruler: ValueRuler? = nil,
        ) {
            self.side = side
            self.value = value
            self.number = number
            self.spokenValue = spokenValue
            self.canDecrease = canDecrease
            self.canIncrease = canIncrease
            self.ruler = ruler
        }

        /// A side never logged.
        public init(notLogged side: Side?) {
            self.side = side
            value = nil
            number = 0
            spokenValue = "not logged"
            canDecrease = false
            canIncrease = false
            ruler = nil
        }

        /// Whether it reads and steps as `other` does, their rulers aside.
        func showsSame(as other: Self) -> Bool {
            side == other.side && value == other.value && number == other.number
                && spokenValue == other.spokenValue
                && canDecrease == other.canDecrease && canIncrease == other.canIncrease
        }
    }

    public struct Line: Identifiable {
        /// The set's round, from 1.
        public let id: Int
        let name: String
        /// The set's number, or its left side's and its right's. Never empty.
        let numbers: [Number]
        /// Whether its name opens a menu of one number for both sides or one for each
        /// (`onSplit`).
        let canSplit: Bool

        public init(id: Int, name: String, numbers: [Number], canSplit: Bool = false) {
            self.id = id
            self.name = name
            self.numbers = numbers
            self.canSplit = canSplit
        }
    }

    let label: String
    /// Whether the numbers are times, "18m 20s", which take more room between the keys.
    let isTime: Bool
    let isVariable: Binding<Bool>
    let lines: [Line]
    /// The line, its number's place in it, and the key.
    let onStep: (Line.ID, Int, StepKey) -> Void
    /// Gives a set's sides a number each, or one for both; nil where none has sides, and the lines
    /// leave no room for them.
    let onSplit: ((Line.ID, Bool) -> Void)?

    /// How far a word or a number narrows to fit its place, before it is cut.
    static let shrink = 0.7

    /// `lines` hold each set's own number while `isVariable`, else every one the shared number.
    public init(
        label: String,
        isTime: Bool = false,
        isVariable: Binding<Bool>,
        lines: [Line],
        onStep: @escaping (Line.ID, Int, StepKey) -> Void,
        onSplit: ((Line.ID, Bool) -> Void)? = nil,
    ) {
        self.label = label
        self.isTime = isTime
        self.isVariable = isVariable
        self.lines = lines
        self.onStep = onStep
        self.onSplit = onSplit
    }

    var choice: some View {
        SegmentedChoice(
            label: label,
            choices: [(false, "Constant"), (true, "Variable")],
            selection: isVariable,
        )
    }

    /// Every number, each set's in turn.
    var numbers: [Double] {
        lines.flatMap(\.numbers).map(\.number)
    }

    /// The sets' numbers added up, by which the row's digits roll up or down as one set's change;
    /// nil while they are one number.
    var total: Double? {
        isVariable.wrappedValue ? numbers.reduce(0, +) : nil
    }
}
