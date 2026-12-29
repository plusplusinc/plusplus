import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// A finished workout opened from Log, whose page (`LoggedWorkoutScreen`) this screen takes over
/// from and gives back to.
struct LoggedPage {
    let id: WorkoutSession.ID
    /// How far it was scrolled as the workout opened.
    let scroll: PageScroll
    /// Whether the screen opens on that page, to turn into the workout.
    let turns: Bool
}

/// The finished workout and the workout itself turn into each other on this screen
/// (`FinishedList`), the rest of it, its bar, Start, and the +, coming and going with them. The
/// page's next day turns it into the workout, after Finish and from Log. From Log, back turns the
/// workout into the page again, by the bar's button or a swipe from the edge; after Finish there
/// is no going back.
enum PageTurn: Equatable {
    /// `isUnderWay` from the turn after what it starts as first draws, so what moves has a start
    /// to move from.
    case toWorkout(WorkoutSession.ID, isUnderWay: Bool)
    case toPage(WorkoutSession.ID, isUnderWay: Bool)

    var id: WorkoutSession.ID {
        switch self {
        case let .toWorkout(id, _), let .toPage(id, _): id
        }
    }

    /// The turn under way, or nil where it already is.
    var begun: Self? {
        switch self {
        case let .toWorkout(id, isUnderWay: false): .toWorkout(id, isUnderWay: true)
        case let .toPage(id, isUnderWay: false): .toPage(id, isUnderWay: true)
        case .toWorkout, .toPage: nil
        }
    }
}

extension WorkoutScreen {
    /// The finished workout showing: the one just finished, or one turning.
    var pageShown: WorkoutSession.ID? {
        isFinished ? session.finished?.workoutSession.id : turn?.id
    }

    /// Whether the screen is a finished workout's, or on its way to one, for all but its list.
    var isPage: Bool {
        switch turn {
        case let .toWorkout(_, isUnderWay): !isUnderWay
        case let .toPage(_, isUnderWay): isUnderWay
        case nil: isFinished
        }
    }

    var isLeavingPage: Bool {
        if case .toWorkout(_, isUnderWay: true) = turn { true } else { false }
    }

    /// The finished workout, over the list, which is laid out under it while it turns.
    func page(_ id: WorkoutSession.ID) -> some View {
        FinishedView(
            session: session,
            id: id,
            arrival: pageArrival,
            isTitleUnderBar: finishedTitleUnderBar,
            toTop: finishedToTop,
            scrolled: turn == .toWorkout(id, isUnderWay: false) ? page?.scroll.y ?? 0 : 0,
            plan: AnyView(nextAndEquipment(hidesDay: true)),
            planName: shownName,
            isLeaving: isLeavingPage,
            willEdit: leavePage,
        )
    }

    private var pageArrival: FinishedView.Arrival? {
        if isFinished || page == nil {
            return .finish(
                from: turnsInPlace ? firstRow.top : nil,
                showsName: turnsInPlace && !isTitleUnderBar,
            )
        }
        if case .toPage = turn {
            return .workout(scrolled: listScroll.y)
        }
        return nil
    }

    /// The next day tapped on the workout just finished. The workout is at rest again, unseen:
    /// its key would come back as Finish, then turn into Start. At its top too, where the page
    /// turns into it: ended partway, its list was still down at the exercise it was on.
    private func leavePage() {
        settleAtOnce()
        scrollPosition.scrollTo(edge: .top)
        if !reduceMotion, let id = pageShown {
            turn = .toWorkout(id, isUnderWay: true)
        }
    }

    /// Whether back turns the workout into the page it was opened from: not while it runs, which
    /// nothing leaves.
    var turnsBack: Bool {
        page != nil && turn == nil && session.workoutSession == nil && !isFinished && phase == .idle
    }

    func turnBack() {
        guard turnsBack, let page else { return }
        guard !reduceMotion else {
            session.popWorkout()
            return
        }
        turn = .toPage(page.id, isUnderWay: false)
    }

    /// Sees a turn through: under way once the page has drawn, then over, on the frame, the page
    /// and the workout by then the same picture.
    func seeTurnThrough() async {
        guard let turn else { return }
        if let begun = turn.begun {
            guard await (try? laterTurn()) != nil else { return }
            self.turn = begun
            return
        }
        let turned = Duration.seconds(FinishedMotion.duration) + .milliseconds(50)
        guard await (try? Task.sleep(for: turned, tolerance: .zero)) != nil else { return }
        if case .toPage = turn {
            // On the frame: the page in Log is what this one has become.
            withTransaction(\.disablesAnimations, true) { session.popWorkout() }
            // Gone with this screen, but for a workout the Watch has started meanwhile.
            guard session.workoutSession != nil else { return }
        }
        withTransaction(\.disablesAnimations, true) { self.turn = nil }
    }
}
