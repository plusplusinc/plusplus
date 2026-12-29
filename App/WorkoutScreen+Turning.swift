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
    /// How wide its day is in the bar, for the bar's glass to open at.
    let dayWidth: CGFloat?
    /// Whether the screen opens on that page, to turn into the workout.
    let turns: Bool
}

/// The finished workout and the workout itself turn into each other on this screen
/// (`FinishedList`), the rest of it, its bar, Start, and the +, coming and going with them. The
/// page's day turns it into the workout, after Finish and from Log. From Log, back turns the
/// workout into the page again, by the bar's button or a swipe from the edge; after Finish there
/// is no going back. The workout's own Logs turn it into a page the same way, whose back is the
/// workout.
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
    /// The finished workout showing: the one just finished, one turning, or one opened from Logs.
    var pageShown: WorkoutSession.ID? {
        isFinished
            ? session.logInPlace ?? session.finished?.workoutSession.id
            : turn?.id ?? session.logInPlace
    }

    /// Whether a finished workout covers the list, turning included.
    var isListCovered: Bool {
        turn != nil || session.logInPlace != nil
    }

    /// Whether back is this screen's own to draw, over one a finish has not just left: to the page
    /// in Log it was opened from, or from a log to the workout. Pushed, it stands in for the
    /// system's until the turn is over, so the two never show together.
    var showsOwnBack: Bool {
        guard !isFinished, !leavesFinish else { return false }
        return page != nil || (isPushed ? isListCovered : isPage)
    }

    /// Whether the screen is a finished workout's, or on its way to one, for all but its list.
    var isPage: Bool {
        switch turn {
        case let .toWorkout(_, isUnderWay): !isUnderWay
        case let .toPage(_, isUnderWay): isUnderWay
        case nil: isFinished || session.logInPlace != nil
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
            plan: AnyView(equipmentLine.padding(.top, Spacing.md)),
            planName: shownName,
            isLeaving: isLeavingPage,
        )
    }

    private var pageArrival: FinishedView.Arrival? {
        if isFinished || leavesFinish {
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

    /// The workout tapped in the day's menu on its page here. The workout is at rest again,
    /// unseen: after a finish its key would come back as Finish, then turn into Start. At its top
    /// too, where the page turns into it: ended partway, its list was still down at the exercise it
    /// was on.
    func leavePage() {
        settleAtOnce()
        scrollPosition.scrollTo(edge: .top)
        if !reduceMotion, let id = pageShown {
            leavesFinish = isFinished
            turn = .toWorkout(id, isUnderWay: true)
        }
    }

    /// A log chosen from the workout's Logs: the workout turns into its page where it is, as it
    /// turns back into the one in Log it was opened from. With Reduce Motion one fades out, then
    /// the other in.
    func openLog(_ id: WorkoutSession.ID) {
        guard turn == nil, phase == .idle else { return }
        session.openLog(id)
        guard session.logInPlace == id else { return }
        finishedTitle = .arriving
        if !reduceMotion {
            turn = .toPage(id, isUnderWay: false)
        }
    }

    /// Whether back turns the workout into the page it was opened from, or a log into the workout:
    /// not while it runs, which nothing leaves.
    var turnsBack: Bool {
        (page != nil || session.logInPlace != nil) && turn == nil
            && session.workoutSession == nil && !isFinished && phase == .idle
    }

    func turnBack() {
        guard turnsBack else { return }
        guard session.logInPlace == nil else {
            leavePage()
            session.closeLog()
            return
        }
        guard let page else { return }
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
        if case .toPage = turn, session.logInPlace == nil {
            // On the frame: the page in Log is what this one has become.
            withTransaction(\.disablesAnimations, true) { session.popWorkout() }
            // Gone with this screen, but for a workout the Watch has started meanwhile.
            guard session.workoutSession != nil else { return }
        }
        withTransaction(\.disablesAnimations, true) {
            self.turn = nil
            leavesFinish = false
        }
    }
}
