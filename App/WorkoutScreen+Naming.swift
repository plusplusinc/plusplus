import DesignSystem
import SwiftUI
import WorkoutStore

/// Typing a section's name where it is, on its card, with a few common ones over the keyboard
/// (`SectionNameChips`).
///
/// The keyboard covers the screen's foot rather than lifting it, so the list scrolls, the least it
/// takes, to keep the name and the start of its first exercise above the keyboard: with room under
/// its end, out of sight, so the last card can get there. Return, a chip, or a touch anywhere else
/// ends the typing, and the list goes back as far as its end, if it was past it.
extension WorkoutScreen {
    /// Puts the caret in `section`'s name at `time`, once its card is there, unless Start was
    /// pressed, a sheet or the drawer opened, or the title was tapped meanwhile.
    func nameSection(_ section: WorkoutSection.ID, at time: ContinuousClock.Instant) {
        let wasInTitle = titleEdit.isEditing
        Task {
            try? await Task.sleep(until: time, tolerance: .zero, clock: .continuous)
            try? await laterTurn()
            guard live == nil, phase == .idle, editing == nil, session.addExercise == nil,
                  !session.isDrawerOpen, !session.isDrawerHeld,
                  wasInTitle || !titleEdit.isEditing,
                  workout.sections.contains(where: { $0.id == section })
            else { return }
            namedSection = section
        }
    }

    func typedName(_ name: String, of section: WorkoutSection.ID) {
        guard section != naming.picked else { return }
        workout.renameSection(section, to: name)
    }

    func pickedName(_ name: String) {
        guard let section = namedSection else { return }
        naming.picked = section
        workout.renameSection(section, to: name)
        namedSection = nil
    }

    /// The name with the caret changed to `new`'s, or to none.
    func namingMoved(to new: WorkoutSection.ID?) {
        naming.head = nil
        if new == nil {
            leaveNamingRoom()
        } else {
            naming.picked = nil
            withTransaction(\.disablesAnimations, true) { hasNamingRoom = true }
        }
    }

    /// Notes where the card's head with the name being typed is. It brings the name into view as
    /// the typing starts, and as the name takes another line.
    func placeName(of section: WorkoutSection.ID, at frame: CGRect) {
        guard section == namedSection else { return }
        let isNew = naming.head?.height != frame.height
        naming.head = frame
        if isNew {
            showName()
        }
    }

    func keyboardRises(to top: CGFloat) {
        naming.keyboardTop = top
        showName()
    }

    func namingScrolled() {
        if naming.isWaiting {
            showName()
        }
    }

    /// Scrolls the least that shows the name, and what follows it, over the keyboard. Until the
    /// room under the list is laid out a scroll there would stop short, so it waits for it.
    private func showName() {
        guard namedSection != nil, let head = naming.head, let keyboard = naming.keyboardTop,
              var extent = rowFrames.extent else { return }
        extent.containerHeight -= max(naming.listBottom - keyboard, 0)
        let wanted = extent.scrolledY(showing: head.minY, to: head.maxY + Self.underName)
        naming.isWaiting = wanted > (rowFrames.extent?.endY ?? 0)
        guard !naming.isWaiting, abs(wanted - extent.scrolledY) > 1 else { return }
        withAnimation(reduceMotion ? nil : .scroll) { scrollPosition.scrollTo(y: wanted) }
    }

    /// Scrolls back to the list's end if it is past it, in the room, then takes the room away.
    private func leaveNamingRoom() {
        naming.isWaiting = false
        guard hasNamingRoom else { return }
        let end = rowFrames.extent.map { max($0.endY - listHeight, 0) } ?? 0
        guard let extent = rowFrames.extent, extent.scrolledY > end, !reduceMotion else {
            return closeNamingRoom()
        }
        withAnimation(.scroll) { scrollPosition.scrollTo(y: end) }
        Task {
            try? await Task.sleep(for: Self.scrollLanding, tolerance: .zero)
            // Another name may have the caret by now.
            if namedSection == nil {
                closeNamingRoom()
            }
        }
    }

    private func closeNamingRoom() {
        withTransaction(\.disablesAnimations, true) { hasNamingRoom = false }
    }

    /// How much of what is under a name stays in view with it: most of an exercise.
    private static let underName = Touch.minimum + Spacing.md
}

/// Where the name being typed, the keyboard, and the list are. Unobserved: only a scroll to the
/// name reads them.
final class SectionNaming {
    /// Where a touch doesn't end the typing: the names.
    let touches = TouchRegions()
    /// The head of the card with the name, in the list's content.
    var head: CGRect?
    /// The top of the keyboard, and what is on it, in the window.
    var keyboardTop: CGFloat?
    /// The bottom of the list between the bars, in the window.
    var listBottom: CGFloat = 0
    /// The section whose name was picked, until one is typed in again: as its field lets go, the
    /// keyboard can still correct what was typed there, in place of the pick.
    var picked: WorkoutSection.ID?
    /// Whether the name waits for the room under the list to be scrolled into view.
    var isWaiting = false
}

/// What typing a section's name needs of the screen around the list.
struct NamingSections: ViewModifier {
    let screen: WorkoutScreen
    @State private var picks = 0
    /// From a name taking the caret until the keyboard has gone, the chips riding down on it, or
    /// the title takes it.
    @State private var showsChips = false

    func body(content: Content) -> some View {
        content
            .onChange(of: screen.namedSection) { _, new in
                if new != nil {
                    showsChips = true
                }
                screen.namingMoved(to: new)
            }
            .onChange(of: screen.titleEdit.isEditing) { _, isEditing in
                if isEditing {
                    showsChips = false
                }
            }
            .onReceive(NotificationCenter.default.publisher(
                for: UIResponder.keyboardDidHideNotification,
            )) { _ in
                // It also hides for a hardware keyboard, with the name still being typed.
                if screen.namedSection == nil {
                    showsChips = false
                }
            }
            // On a view of no size: it counts itself among the places a touch is inside.
            .background {
                Color.clear.frame(width: 0, height: 0)
                    .onTouchDownOutside(screen.naming.touches) {
                        if screen.namedSection != nil {
                            screen.namedSection = nil
                        }
                    }
            }
            .onReceive(NotificationCenter.default.publisher(
                for: UIResponder.keyboardWillShowNotification,
            )) { note in
                let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
                if let frame {
                    screen.keyboardRises(to: frame.minY)
                }
            }
            .toolbar {
                ToolbarItem(placement: .keyboard) {
                    if showsChips {
                        SectionNameChips { name in
                            guard screen.namedSection != nil else { return }
                            picks += 1
                            screen.pickedName(name)
                        }
                        .modifier(KeyboardArrival())
                    }
                }
                .sharedBackgroundVisibility(.hidden)
            }
            .sensoryFeedback(.picked, trigger: picks)
    }
}

/// The chips coming with the keyboard: as it rises, the system slides its toolbar in from the side
/// and grows it, over the list, so what is on it fades in once that is nearly done.
private struct KeyboardArrival: ViewModifier {
    @State private var hasArrived = false

    /// How long the keyboard takes to bring its toolbar nearly to its place.
    private static let rise: TimeInterval = 0.25

    func body(content: Content) -> some View {
        content
            .animation(.fade.delay(Self.rise)) { $0.opacity(hasArrived ? 1 : 0) }
            .onAppear { hasArrived = true }
    }
}
