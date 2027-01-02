import DesignSystem
import SwiftUI
import WorkoutStore

/// The workout's sections as cards on the rail, and making, removing, and filling them. Naming one
/// is `WorkoutScreen+Naming.swift`'s.
///
/// "New section", in an exercise's sheet and in the menu a hold on it opens, puts that exercise,
/// and all below it in its section, in a card of their own, and "Add section", under the cards, an
/// empty one at the bottom; either way its name is then ready to type. None of it is offered during
/// a workout, where a card shows its name and no menu.
extension WorkoutScreen {
    /// One for each section of `drawn`, the workout as the list draws it, none for one that has
    /// none. An exercise swapped partway has both its rows in its section.
    func sectionCards(of drawn: Workout) -> [RailCard<WorkoutExercise.ID>] {
        drawn.sections.map { section in
            RailCard(id: section.id, rows: drawn.rows(in: section.id).map(\.id))
        }
    }

    /// What each section's card shows beside its exercises. In a workout there is nothing to name
    /// or to fill, so an unnamed section shows no name and an empty one doesn't show: from Start's
    /// grow, not its press, when they would move the list ahead of it. A card's top is where the
    /// list lands the exercise first in it (`landingSection(of:)`).
    func sectionViews(
        isWorkingOut: Bool,
        tracking: RowTracking,
    ) -> RailCardViews<some View, AddExerciseRow> {
        let names = Dictionary(
            workout.sections.map { ($0.id, $0.name) },
            uniquingKeysWith: { first, _ in first },
        )
        return RailCardViews(hidesEmpty: isWorkingOut) { id in
            SectionHead(
                id,
                name: names[id] ?? "",
                isEditable: !isWorkingOut,
                focus: $namedSection,
                touches: naming.touches,
                rename: { typedName($0, of: id) },
                remove: { removeSection(id) },
            )
            .landingMark(id == tracking.section, upTo: Self.tallestHead)
            .reportingFrame(tracking.isOn || id == namedSection) {
                placeCard(of: id, at: $0, placing: tracking.placing)
                placeName(of: id, at: $0)
            }
        } empty: { id in
            AddExerciseRow {
                // VoiceOver presses it with no touch to end an edit, or to come down outside one.
                touchedDownOutsideTitle()
                namedSection = nil
                tappedToAdd(in: id)
            }
        }
    }

    /// Under the cards, the button that adds one.
    @ViewBuilder
    func addSectionButton(isWorkingOut: Bool) -> some View {
        if !workout.sections.isEmpty, !isWorkingOut {
            AddSectionButton(add: addSection)
                .accessibilityIdentifier("workout.addSection")
                .transition(.opacity)
        }
    }

    /// "New section" for `id`; nil where none can start: in a workout, and on the exercise,
    /// or superset, already first in its section.
    func newSection(at id: WorkoutExercise.ID) -> (() -> Void)? {
        guard live == nil, workout.canStartSection(at: id) else { return nil }
        return { startSection(at: id) }
    }

    /// The card forms as the sheet, or the menu, goes, and its name takes the caret once both the
    /// card has formed and they have gone, so the keyboard never crosses them: a menu takes no
    /// longer. It forms a turn after the tap: in the one that closes the sheet, the rows jumped to
    /// their places in one frame, which Remove's there don't; why is not known.
    private func startSection(at id: WorkoutExercise.ID) {
        let tapped = ContinuousClock.now
        Task {
            try? await laterTurn()
            guard live == nil,
                  let section = changeSections({ $0.startSection(at: id) })
            else { return }
            // The card starts to move once it is laid out, which takes a few frames.
            try? await laterTurn()
            nameSection(section, at: max(.now + Self.cardForms, tapped + Self.exerciseSheetGone))
        }
    }

    private func addSection() {
        nameSection(changeSections { $0.addSection() }, at: .now)
    }

    /// Its exercises stay, in the card above or below.
    private func removeSection(_ id: WorkoutSection.ID) {
        changeSections { $0.removeSection(id) }
    }

    /// Makes `change`, the rows and the cards moving as one, and the rail drawing its line once
    /// meanwhile (`cardChange`): a card's end moving among the rows would leave a gap in it. With
    /// Reduce Motion, the list crossfades to it.
    @discardableResult
    private func changeSections<Result>(_ change: (inout Workout) -> Result) -> Result {
        closeHeartRate()
        var changed = workout
        let result = change(&changed)
        guard !reduceMotion else {
            withAnimation(Self.crossfadeCurve) {
                listChanges += 1
                workout = changed
            }
            return result
        }
        var transaction = Transaction(animation: .railChange)
        transaction.isCardChange = true
        withTransaction(transaction) {
            drawLineOnce()
            workout = changed
        }
        return result
    }

    /// Has the rail draw its line once until a change to its cards, made with this, settles.
    func drawLineOnce() {
        let id = UUID()
        cardChange = id
        Task {
            try? await Task.sleep(for: Self.cardsSettled, tolerance: .zero)
            if cardChange == id {
                cardChange = nil
            }
        }
    }

    /// A new card's motion, and its name fading in. The keyboard holds the app up
    /// for about 0.2 s as it comes (measured on an iPhone 17 Pro, iOS 27.4): any sooner, the card
    /// stood still short of its place, then jumped to it.
    private static let cardForms: Duration = .seconds(Motion.railChange + Motion.fade / 2)

    /// `.railChange`, and the end of it that no longer shows.
    private static let cardsSettled: Duration = .seconds(Motion.railChange * 2)
}
