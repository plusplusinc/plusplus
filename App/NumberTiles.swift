import DesignSystem
import SwiftUI
import WorkoutStore

/// Numbers of a finished workout to change in place, a tile for each (`ValueTiles`), which open
/// what the exercise's own sheet has (`PlanValueRow`): next time's (`NextTime`), or what one set
/// was logged at (`OpenedExercise`). Every change is saved as it is made, a ruler's drag at the
/// lift and as it comes to rest. The page scrolls along with a stepper that opens, only as far as
/// it takes to show it and its tile, clear of the heart rate and of Done.
struct NumberTiles: View {
    /// The row at the numbers; a change to its plan is the numbers' change.
    @Binding var item: WorkoutExercise
    let parts: [PlanPart]
    /// The one open on its stepper.
    let open: PlanPart?
    /// What a tile is known as to the page.
    let id: (PlanPart) -> AnyHashable
    /// The names of the exercises in a superset with it, which share its round count, or nil.
    var partners: String?
    /// What a set is called where each can have its own number; nil for one set's numbers.
    var word: String?
    let onOpen: (PlanPart?) -> Void

    /// The row as a ruler's drag has it, until the drag lifts: each change is a store write.
    @State private var hold = RulerHold<WorkoutExercise>()
    @Environment(\.pageScroll) private var pageScroll
    @Environment(\.locale) private var locale

    var body: some View {
        ValueTiles(count: parts.count) {
            ForEach(parts, id: \.self) { part in
                tile(part)
                    .environment(\.valueTileID, id(part))
            }
        }
        .onChange(of: item) { hold.landed() }
        // Left while a ruler coasts: what it showed last is saved.
        .onDisappear { rulerMoved(.resting) }
    }

    private func tile(_ part: PlanPart) -> some View {
        // In a superset, sets are rounds, shared with its partners, as in the exercise's sheet.
        let partners = part == .sets ? partners : nil
        return PlanValueRow(
            item: held,
            part: part,
            label: partners == nil ? nil : "Rounds",
            note: partners.map { "Shared with \($0)" },
            spokenValue: partners.map { _ in item.value(of: part, locale: locale) },
            isOpen: open == part,
            onToggle: {
                let next = open == part ? nil : part
                pageScroll.grow(next.map(id)) { onOpen(next) }
            },
            onRulerMotion: rulerMoved,
            bySet: word.map { word in
                .init(word: word) { change in pageScroll.grow(id(part), change) }
            },
        )
    }

    private var held: Binding<WorkoutExercise> {
        Binding {
            hold.row(over: item)
        } set: { changed in
            if let changed = hold.change(changed, stored: hold.current(item)) {
                item = changed
            }
        }
    }

    private func rulerMoved(_ motion: RulerMotion) {
        if let row = hold.move(motion, over: item) {
            item = row
        }
    }
}
