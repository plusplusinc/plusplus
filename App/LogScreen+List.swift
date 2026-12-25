import DesignSystem
import Session
import SwiftUI
import WorkoutStore

// What Log shows under its bar: what stays put (`header(_:)`), and the workouts scrolling under
// it, or the empty line and Go to Workouts.

extension LogScreen {
    /// With nothing logged, under the empty calendar.
    static let noWorkoutSessionsText = "Today is a good day to go from 0 to 1."
    static let goToWorkoutsLabel = "Go to Workouts"

    func content(_ log: WorkoutLog, weeks: LogWeeks) -> some View {
        let showsHealthPrompt = session.healthPrompt != .nothing
        return VStack(alignment: .leading, spacing: 0) {
            header(log, weeks: weeks)
                .padding(.horizontal, Spacing.md)
                .padding(.top, Spacing.md)
                .padding(.bottom, Spacing.sm)
            workoutSessionList(log, weeks: weeks)
        }
        // The card's room closes as it fades, cut off where the calendar and rows have risen
        // to (`CutAway`). With Reduce Motion nothing rises: the card fades with its room kept,
        // then the room closes in one step (`afterCardCrossfade`); coming in, the room opens
        // at once and the card fades in over it.
        .animation(healthOfferAnimation(showing: showsHealthPrompt), value: showsHealthPrompt)
    }

    private func workoutSessionList(_ log: WorkoutLog, weeks: LogWeeks) -> some View {
        ScrollView {
            // The rows are always there, the empty part under their place while they are none:
            // the first workout ever comes in where the first row goes, as any other
            // does, and never rides up from where the empty part sat. Stacked, not laid over
            // the rows in a ZStack: there, at the largest text sizes, Go to Workouts' label
            // was cut short on one line rather than wrapping.
            VStack(alignment: .leading, spacing: 0) {
                workoutSessionRows(log)
                if log.workoutSessions.isEmpty {
                    noWorkoutSessions
                        .opacity(emptyGivesWay ? 0 : 1)
                        .allowsHitTesting(!emptyGivesWay)
                        .accessibilityHidden(emptyGivesWay)
                        // Gone at once once faded: its fade is `emptyGivesWay`'s.
                        .transition(.asymmetric(insertion: .opacity, removal: .identity))
                } else {
                    usagePromptSlot(session.usagePrompt)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.md)
            .padding(.bottom, Spacing.xl)
            // With nothing logged, the empty line and Go to Workouts center in the room under
            // the calendar; where they need more, at the largest sizes, it scrolls.
            .frame(minHeight: log.workoutSessions.isEmpty ? visibleHeight : nil, alignment: .top)
        }
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.containerSize.height - geometry.contentInsets.top
                - geometry.contentInsets.bottom
        } action: { _, height in
            visibleHeight = height
        }
        .onScrollTargetVisibilityChange(idType: WorkoutSession.ID.self) { ids in
            inView = ids
            follow(ids, in: log, weeks: weeks)
        }
        // A new week, the oldest workout deleted, or a text size that shows fewer weeks can leave
        // the same workouts in view.
        .onChange(of: weeks.starts) { follow(inView, in: log, weeks: weeks) }
        .onChange(of: weekCount) { follow(inView, in: log, weeks: weeks) }
        // The rows go under the calendar.
        .scrollEdgeShades(.top)
        // One row open at a time, closed by a scroll or a tap anywhere else.
        .swipeActionsContainer()
    }

    private func healthOfferAnimation(showing: Bool) -> Animation? {
        guard reduceMotion else { return .snappy }
        return showing ? nil : .afterCardCrossfade
    }

    /// The ask to sync to Apple Health, first on Log above the count, once a workout has
    /// been finished, whenever Health reads as never asked and Log holds a finished workout,
    /// until its × dismisses it for good (`AppSession.healthPrompt`). "Sync to Apple Health" is
    /// the session's one ask (`AppSession.syncFromPrompt()`): Apple's sheet, then every workout
    /// in Log sent once it allows, and the prompt goes as the answer is read; answered Don't
    /// Allow, a note says the Health app can turn it on. The × leaves a note that Settings can.
    /// The row gives way to a note in place (`promptSwap(isNote:reduceMotion:)`); the note goes
    /// on its OK, its fill run out, or Log left, by the leave the row takes after Allow. It is
    /// in Log's first frame after a finish, the access read since launch, so it doesn't come in
    /// over the workout arriving; only a read landing while Log is open, as with Log opened
    /// moments after a launch, brings it in, on its leave run backward.
    func healthPromptSlot(_ prompt: HealthPrompt) -> some View {
        let health = session.health
        return ZStack {
            switch prompt {
            case .nothing: EmptyView()
            case .offered:
                PromptRow(
                    "Sync to Apple Health",
                    take: { Task { await session.syncFromPrompt() } },
                    dismiss: { health.declineOffer() },
                )
                .promptSwap(isNote: false, reduceMotion: reduceMotion)
            case let .note(note):
                PromptNote(Self.healthNoteText(note), end: { health.endNote() })
                    .id(note)
                    .onDisappear { health.endNote() }
                    .promptSwap(isNote: true, reduceMotion: reduceMotion)
            }
        }
        .animation(reduceMotion ? .fade : .snappy, value: prompt)
    }

    static func healthNoteText(_ note: HealthPrompt.Note) -> String {
        switch note {
        // The app's own Settings, named so it isn't read as the phone's, which has no entry
        // for this; its stops joined by no-break spaces so no line ends on the arrow.
        case .dismissed:
            "You can enable sync later in PlusPlus\u{A0}Settings\u{A0}›\u{A0}Apple\u{A0}Health."
        case .denied: "You can enable sync later in Apple\u{A0}Health."
        }
    }

    /// The one ask to share usage data (`AppSession.usagePrompt`): a quiet line last in the list,
    /// so it comes in with the first workout and sinks under each one after it. Share leaves a
    /// note in its place that Settings can turn it off, which goes as the Health prompt's does;
    /// the × leaves nothing. Nothing is under it, so it only fades.
    private func usagePromptSlot(_ prompt: UsagePrompt) -> some View {
        ZStack {
            switch prompt {
            case .nothing: EmptyView()
            case .offered:
                QuietAsk(
                    "Share usage data to help improve PlusPlus?",
                    yes: "Share",
                    take: { Task { await session.shareUsageFromPrompt() } },
                    dismiss: { session.usage.stop() },
                )
                .padding(.top, Spacing.md)
                .promptSwap(isNote: false, reduceMotion: reduceMotion)
            case .thanks:
                PromptNote(
                    Self.usageThanksText,
                    end: { session.usage.endThanks() },
                )
                .padding(.top, Spacing.md)
                .onDisappear { session.usage.endThanks() }
                .promptSwap(isNote: true, reduceMotion: reduceMotion)
            }
        }
        .animation(reduceMotion ? .fade : .snappy, value: prompt)
    }

    /// Its stops joined by no-break spaces, as the Health notes' are.
    private static let usageThanksText = "Thanks. You can turn this off in "
        + "PlusPlus\u{A0}Settings\u{A0}›\u{A0}Usage\u{A0}data."

    private var noWorkoutSessions: some View {
        VStack(spacing: Spacing.md) {
            Text(Self.noWorkoutSessionsText)
                .font(.ppRowDetail)
                .foregroundStyle(.pp(.textSecondary))
                .multilineTextAlignment(.center)
            Button(Self.goToWorkoutsLabel, action: goToWorkouts)
                .buttonStyle(.pill)
                .accessibilityIdentifier("log.goToWorkouts")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Lazy, since Log lists every finished workout there is. A row swiped left shows the
    /// system's red Delete, which asks first in a centered alert, "Delete from Log?" over the
    /// name and day (`LogScreen.delete(_:)`).
    private func workoutSessionRows(_ log: WorkoutLog) -> some View {
        let shown = log.workoutSessions.filter { !leaving.contains($0.id) }
        // The system draws a swiped action inset from its row's end, so the row it swipes runs
        // past Log's margin to that inset short of the screen's edge, and Delete ends in
        // line with the line under the row, as on Workouts.
        let overhang = Spacing.md - WorkoutsScreen.swipeInset
        return LazyVStack(alignment: .leading, spacing: 0) { ForEach(shown) { workoutSession in
            let name = Self.name(of: workoutSession)
            let spoken = workoutSession.spokenLogLine(locale: locale, calendar: calendar)
            Button {
                openWorkoutSession(workoutSession.id)
            } label: {
                LogRow(
                    name,
                    detail: workoutSession.logLine(locale: locale, calendar: calendar),
                    spoken: "\(name), \(spoken)",
                )
                .overlay(alignment: .bottom) { RowLine() }
                .padding(.trailing, overhang)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("log.workout")
            .swipeActions(edge: .trailing) {
                Button("Delete", role: .destructive) { askToDelete(workoutSession) }
            }
            .padding(.trailing, -overhang)
            // Deleted, it goes as the Apple Health card does, so the row rising into its room
            // never shows over its words (`delete(_:)`).
            .transition(.asymmetric(
                insertion: .opacity,
                removal: reduceMotion ? .fade : AnyTransition(.cutAway),
            ))
            .opacity(workoutSession.id == fadingIn ? 0 : 1)
            .onAppear { fadesIn(workoutSession.id) }
        } }
        .scrollTargetLayout()
        // With Reduce Motion a workout coming in moves nothing: the rows take their places at
        // once, and the new one fades in from its own.
        .transaction(value: arriving) {
            if reduceMotion {
                $0.animation = nil
            }
        }
    }

    /// Fades in the workout just finished, with Reduce Motion, once its row is in place.
    private func fadesIn(_ id: WorkoutSession.ID) {
        guard id == fadingIn else { return }
        withAnimation(.snappy) { fadingIn = nil }
    }

    /// A workout session's name as it was, New workout for an empty one.
    static func name(of workoutSession: WorkoutSession) -> String {
        workoutSession.workoutName.isEmpty ? WorkoutNamer.unnamed : workoutSession.workoutName
    }

    /// A gain in green; anything else in gray; nothing for a change of measure.
    static func tag(_ change: Change, locale: Locale) -> LogTag? {
        guard let text = change.text(locale: locale) else { return nil }
        return change.isUp ? .gain(text) : .quiet(text)
    }
}
