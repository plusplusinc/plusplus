import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// The screen after a workout, from Finish until Done: how it went, and what differed from the
/// plan, to act on. From the top: the workout's name where its own screen had it, and its day;
/// how long it took, large, with the average and highest heart rate where the Watch read any;
/// the workout as a line of time (`SetTimeline`); and how many exercises and sets, a row that
/// opens every set done (`ReviewScreen`).
///
/// Under them, only where something was done at other numbers than planned, "Next time": each such
/// exercise with its plan and what was done as two cards (`PlanChoice`). The plan is what next
/// time follows until the other is picked; a pick saves at once, and picking the plan again puts
/// it back. An exercise with no set done is named, with nothing to choose. A workout done as
/// planned says so and shows none of it.
///
/// It takes the workout's place at once, its name and key where the workout's were, and the rest
/// fades in: fading the two screens into each other dimmed everything behind them and showed
/// each one's text through the other's.
///
/// Purple is what was done; green, more than planned; yellow, less. Done goes to Log through the
/// drawer, where the workout comes in, and is the one way off this screen: the drawer keeps shut
/// (`AppSession.isDrawerLocked`), so ++ isn't here. With VoiceOver, Done goes straight there.
struct FinishedScreen: View {
    let session: AppSession

    @State private var isReviewing = false
    @State private var hasArrived = false
    @AccessibilityFocusState private var isNameFocused: Bool
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    var body: some View {
        NavigationStack {
            // Kept by the session through the trip to Log, so what shows never blanks as it goes.
            if let finished = session.finished {
                content(finished)
                    .navigationDestination(isPresented: $isReviewing) {
                        ReviewScreen(session: session)
                    }
            }
        }
    }

    private func content(_ finished: FinishedWorkout) -> some View {
        let times = finished.workoutSession.timesOfDay(locale: locale)
        return ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                title(finished.workoutSession)
                Group {
                    length(finished)
                    SetTimeline(
                        marks: finished.doneSets.map {
                            .init(at: $0.at, isMore: $0.isMore, isLess: $0.isLess)
                        },
                        heartRate: finished.heartRateLine?.runs.map { run in
                            run.map { CGPoint(x: $0.at, y: $0.level) }
                        } ?? [],
                        start: times.start,
                        finish: times.finish,
                        spoken: finished.spokenTimeline(locale: locale),
                    )
                    InfoRow(
                        doneText(finished),
                        value: "Review",
                        destination: .screen { isReviewing = true },
                    )
                    .overlay(alignment: .bottom) { RowLine() }
                    nextTime(finished)
                }
                .opacity(hasArrived ? 1 : 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.md)
            // Where the workout's own title sits.
            .padding(.top, RailRowMetrics.verticalInset)
            .padding(.bottom, Spacing.lg)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background { Color.pp(.background).ignoresSafeArea() }
        // Named for the back button's menu, its place in the bar empty: the bar keeps its room,
        // so the name doesn't move as this screen takes the workout's place.
        .navigationTitle(LogScreen.name(of: finished.workoutSession))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(removing: .title)
        .primaryKeyBar(isPresented: true) {
            Button("Done", action: done)
        }
        .onAppear {
            // Once: back from Review, VoiceOver stays where it was.
            if !hasArrived {
                isNameFocused = true
            }
            withAnimation(.fade) { hasArrived = true }
            #if DEBUG
            if LaunchOptions.seedsHeartRate {
                let workoutSession = finished.workoutSession
                session.take(LaunchOptions.heartRates(of: workoutSession), of: workoutSession.id)
            }
            #endif
        }
    }

    private func title(_ workoutSession: WorkoutSession) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(LogScreen.name(of: workoutSession))
                .ppScreenTitleFont()
                .foregroundStyle(.pp(.textPrimary))
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($isNameFocused)
            Text(AttributedString.monoNumbers(
                workoutSession.dayText(locale: locale, calendar: .current),
                font: .ppRowDetailNumber,
            ))
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
            .opacity(hasArrived ? 1 : 0)
        }
    }

    private func length(_ finished: FinishedWorkout) -> some View {
        let line = finished.heartRateLine
        return WorkoutFigures(
            length: finished.workoutSession.lengthFigures(locale: locale).map {
                .init($0.number, $0.unit)
            },
            small: line.map {
                [
                    .init($0.average.formatted(.number.locale(locale)), "avg bpm"),
                    .init($0.highest.formatted(.number.locale(locale)), "highest"),
                ]
            } ?? [],
            spoken: finished.spokenLength(locale: locale),
        )
    }

    /// "5 exercises, 16 sets", its numbers in done's purple.
    private func doneText(_ finished: FinishedWorkout) -> AttributedString {
        finished.doneText(locale: locale).reduce(into: AttributedString()) { line, run in
            var text = AttributedString(run.text)
            if run.isNumber {
                text.font = .ppRowTitleNumber
                text.foregroundColor = .pp(.done)
            }
            line += text
        }
    }

    @ViewBuilder
    private func nextTime(_ finished: FinishedWorkout) -> some View {
        let differences = finished.differences(locale: locale)
        if !differences.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("Next time")
                        .font(.ppPrimaryKey)
                        .foregroundStyle(.pp(.textPrimary))
                        .accessibilityAddTraits(.isHeader)
                    Text("Keep the plan, or use what you did.")
                        .font(.ppRowDetail)
                        .foregroundStyle(.pp(.textSecondary))
                }
                ForEach(differences) { difference in
                    PlanChoice(
                        difference.name,
                        parts: difference.parts.map(PlanChoice.Part.init),
                        takesDone: finished.adopted.contains(difference.id),
                    ) { session.adopt(difference.id, $0) }
                }
            }
        }
        if let notDone = finished.notDoneText(locale: locale) {
            Text(notDone)
                .font(.ppRowDetail)
                .foregroundStyle(.pp(.textSecondary))
        }
    }

    private func done() {
        guard !voiceOver else {
            session.showLog()
            return
        }
        session.showThroughDrawer(.log, reduceMotion: reduceMotion)
    }
}

extension PlanStanding {
    init(_ against: AgainstPlan) {
        self = switch against {
        case .same: .same
        case .more: .more
        case .less: .less
        }
    }
}

extension PlanChoice.Part {
    fileprivate init(_ part: PlanDifference.Part) {
        self.init(
            planned: part.planned,
            done: part.done.map { .init($0.text, PlanStanding($0.against)) },
            unit: part.unit,
            standing: part.direction.map(PlanStanding.init),
        )
    }
}
