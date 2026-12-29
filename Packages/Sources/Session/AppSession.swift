import Calendars
import Foundation
import Health
import Observation
import OSLog
import Reminders
import WorkoutStore

/// The workout open on screen, which screen shows, the switch to another workout, and the
/// workout session in progress on it.
///
/// It owns saving, so a switch waits for the last edit to land before opening the next workout:
/// an edit just before a switch is never lost, and the workout opened is newer than the one left.
@Observable
public final class AppSession {
    /// The open workout as it is now, edits included, held here alone. Its screen draws it and
    /// edits it through `edit(_:to:storing:)`; another's id gives a fresh screen.
    public internal(set) var current: Workout
    /// Opened by `openDrawer()`, which a locked drawer refuses (`isDrawerLocked`); shut by
    /// `closeDrawer()`.
    public private(set) var isDrawerOpen = false
    /// The workout screen's open sheets, a row's and Add exercise, each through its open and close.
    public private(set) var rowSheet: RowSheet?
    public internal(set) var addExercise: AddExerciseSheet?
    /// The adds still coming in onto the workout screen, oldest first, each until it has landed,
    /// or is held for its sheet, or a later add has taken it over (`AddArrival`).
    @ObservationIgnored var arrivals: [AddArrival] = []
    /// What Add exercise is narrowed by in the open workout, kept from one opening to the next
    /// until cleared; a different workout starts with none (`show(_:on:)`), except one the
    /// Workouts list's Create workout row makes, which starts on its filters (`startNew(from:)`).
    public var addExerciseFilter = ExerciseFilter()
    /// The workout as the Create workout row's New made it, until its screen shows and, with no
    /// edit since, opens Add exercise (`takeAddExerciseOnShow(after:isTouched:)`); else nil.
    @ObservationIgnored var opensAddExerciseOnShow: Workout?
    /// A finger holds the drawer, through `holdDrawer(_:)`: a swipe under way.
    public private(set) var isDrawerHeld = false
    /// Where `show(_:after:throughDrawer:markWait:)` moved the drawer's mark, kept through the
    /// close until the drawer next shows; nil otherwise, when it marks what showed as it opened.
    public internal(set) var drawerMark: Showing?
    /// The workout a finish ended, from Finish until Log takes it into its list
    /// (`takeJustFinished()`) or the app goes to show another place (`endTrip(showing:)`).
    /// Unobserved: observed, Log taking it redrew the drawer's content as it closed.
    @ObservationIgnored public internal(set) var justFinished: WorkoutSession.ID?
    /// The trip through the drawer under way. Unobserved: what is drawn reads `isHeldStill`.
    @ObservationIgnored var trip: DrawerTrip? {
        didSet {
            if (oldValue?.step == .lead) != (trip?.step == .lead) {
                withMutation(keyPath: \.isHeldStill) { }
            }
        }
    }

    /// The clock those beats sleep on: a test steps its own.
    @ObservationIgnored var beatClock: any Clock<Duration> = ContinuousClock()
    /// Where the app is, under the drawer (`Screen`).
    public internal(set) var screen = Screen.workout { didSet { logInPlace = nil } }
    /// The finished workout showing in the place of the workout it was a time through, or of the
    /// one just finished (`openLog(_:)`): gone as the screen changes or a workout starts.
    public internal(set) var logInPlace: WorkoutSession.ID?
    /// Where the workout just finished was as it was finished (`workoutScreen`).
    var finishedOn = Screen.workout
    /// The finished workout sessions as of the last read (`refreshLog()`), with any finished since
    /// (`finish(at:)`); nil until the first read.
    public internal(set) var log: WorkoutLog?
    /// The finishes alone, as launch reads them before its first frame (`refreshFinishes()`),
    /// with any finished since, until the whole log is read; nil otherwise.
    var finishesBeforeLog: [WorkoutFinish]?
    /// Called as each read of the log lands, not as one fails: how the Watch's link answers what
    /// it was asked before the log was read (`PhoneLink`).
    @ObservationIgnored var onLogRead: [() -> Void] = []
    /// Counts the finishes and the deletes from Log, so a read of the log begun before one reads
    /// again (`refreshLog()`).
    @ObservationIgnored var finishes = 0
    /// The read of the log under way, which a call to `refreshLog()` meanwhile waits for.
    @ObservationIgnored var logRead: Task<Void, Never>?
    /// The workout session in progress on the open workout, from Start until Finish or Discard.
    public private(set) var workoutSession: WorkoutSession? {
        didSet {
            isInProgress = workoutSession != nil
            if oldValue?.id != workoutSession?.id {
                logInPlace = nil
                heartRates = []
                heartRate = nil
            }
        }
    }

    /// End's dialog, waiting for its answer (`askToEnd(at:)`).
    @ObservationIgnored var endAsk: EndAsk?
    @ObservationIgnored let leftOpenMemory: LeftOpenMemory
    /// The workout last finished, for its screen to show it so (`Screen.finished`), from its Finish
    /// until the next one.
    public internal(set) var finished: FinishedWorkout?
    /// Whether a workout is in progress: unlike `workoutSession`, no set logged changes it.
    public private(set) var isInProgress = false
    /// The Watch's newest heart rate in the workout, as `PhoneLink` heard it; shown while fresh
    /// (`HeartRate.shown(_:startedAt:at:)`). Never stored, and gone as the workout ends: the next
    /// one's readings count from before its time starts (`LiveWorkout.heartRateStart`), where this
    /// one's last could still fall.
    public internal(set) var heartRate: HeartRate?
    /// What stands between the Watch and this phone's heart rate, as `PhoneLink` hears of it.
    var heartRateSource = HeartRateSource()
    /// Called as the person asks to look for the heart rate again, with whether Apple Health was
    /// just allowed: how `PhoneLink` hears of it.
    @ObservationIgnored var onHeartRateSought: ((Bool) -> Void)?
    /// Called as each newest reading is taken: how the Live Activity (`followHeartRate(_:)`)
    /// hears of it. Apart from `onWorkoutChange`, which also sends the workout to the Watch.
    @ObservationIgnored var onHeartRate: [() -> Void] = []
    /// Every reading of the workout in progress the phone has heard, in order, for its graph.
    /// Never stored, and gone as the workout ends.
    public internal(set) var heartRates: [HeartRate] = []
    /// Every exercise there is to pick, the ones created this session included.
    public internal(set) var exercises: ExerciseList
    /// The exercises whose delete is confirmed and not yet stored
    /// (`deleteExercise(_:weightUnit:once:)`). Read only by taps, never by a view's body.
    @ObservationIgnored var deleting: Set<Exercise.ID> = []
    /// Called after every change to the workout or its session, at the write, with the session's
    /// write: how the Watch (`PhoneLink`) and the Live Activity (`followWorkout(_:)`) hear of it.
    @ObservationIgnored var onWorkoutChange: [(WorkoutSessionWrite?) -> Void] = []
    /// The workout screen showing the open workout (`attach(_:)`).
    @ObservationIgnored var shownScreen: ShownScreen?

    /// The days and workouts planned on Routine (`AppSession+Routine.swift`), and its saves, each
    /// after the last.
    public internal(set) var routine = Routine()
    @ObservationIgnored var routineSave: Task<Void, Never>?
    /// The workouts coming in the next 14 days, each at its day's time, by day; nil until they are
    /// known. Changes only where they differ, whatever changed (`followUpcoming()`).
    public internal(set) var upcoming: [UpcomingWorkout]?
    /// Today, for the routine and Log; a launch argument sets another day. `newDay()` redraws
    /// with it.
    public var now: () -> Date = { .now }
    /// The saved workouts as of the last read, with each workout left since.
    var saved: [Workout] = []
    /// Whether the saved workouts have been read, so a list with none can say so: not before the
    /// first read lands, nor when none could be read.
    public internal(set) var hasReadSaved = false
    @ObservationIgnored var lastNumbers = LastNumbersKept()
    var isSwitching = false {
        didSet { if !isSwitching { endSwitchWaits() } }
    }

    /// Writes waiting for the switch or exercise change under way to end (`afterSwitching()`).
    @ObservationIgnored var switchEndWaiters: [CheckedContinuation<Void, Never>] = []
    /// Counts the changes of the workout showing or the list, so a read one overtook is dropped.
    @ObservationIgnored var switches = 0
    /// The workout launch opened, and the day it did, while it shows untouched: no edit, no
    /// Start, no other workout shown since. A new day may open another (`newDay(weightUnit:)`).
    @ObservationIgnored var launchPick: (id: Workout.ID, day: Date)?

    /// Saving finished workouts to Apple Health.
    public let health: HealthSaving
    /// Reminders before the workouts coming.
    public let reminders: WorkoutReminders
    /// The workouts coming, kept in Calendar once turned on.
    public let calendar: WorkoutCalendar
    /// Nil only in previews and tests: switching works in memory, and nothing saves. The app
    /// opens no session without a store (`init(opening:weightUnit:now:namer:health:defaults:)`).
    @ObservationIgnored let store: Store?
    /// Every write to it, and those it refused, made again until they land.
    @ObservationIgnored let writes: StoreWrites
    /// Names a workout session after its workout, at Start and again at Finish.
    @ObservationIgnored let namer: WorkoutNamer
    /// Where every change to the workout goes, to be saved one at a time in the order they
    /// happened, so an older version can never land last. Only the newest unsaved one waits.
    @ObservationIgnored var saves: AsyncStream<WorkoutSave>.Continuation
    @ObservationIgnored var saving: Task<Void, Never>
    /// A moving edit, as a ruler dragged or coasting (`holdSaves(_:)`): its newest save held
    /// unsent, and the beat that sends it.
    @ObservationIgnored var holdsSaves = false
    @ObservationIgnored var heldSave: WorkoutSave?
    @ObservationIgnored var heldSaveBeat: Task<Void, Never>?
    /// Where every change to a workout session goes, saved in the order they happened. Each
    /// waits its turn: one workout session's end and the next one's start can both be waiting,
    /// and keeping only the newest would drop the end, leaving the first in progress in the store.
    @ObservationIgnored
    let workoutSessionWrites: AsyncStream<WorkoutSessionQueueEntry>.Continuation
    /// Apple Health's catch-ups, one at a time, from the first asked (`catchUpHealth()`), and
    /// whether one is queued and not yet started, which covers any asked meanwhile.
    @ObservationIgnored lazy var healthJobs = startHealthJobs()
    @ObservationIgnored var isCatchUpWaiting = false

    public init(
        workout: Workout,
        workoutSession: WorkoutSession? = nil,
        exercises: ExerciseList = .builtIn,
        store: Store?,
        namer: WorkoutNamer,
        health: HealthSaving = HealthSaving(client: .unavailable),
        reminders: WorkoutReminders = WorkoutReminders(client: .unavailable),
        calendar: WorkoutCalendar = WorkoutCalendar(client: .unavailable),
        defaults: UserDefaults = .standard,
    ) {
        self.namer = namer
        self.health = health
        self.reminders = reminders
        self.calendar = calendar
        current = workout
        leftOpenMemory = LeftOpenMemory(defaults: defaults)
        self.workoutSession = workoutSession.map(leftOpenMemory.restoring)
        isInProgress = workoutSession != nil // `didSet` doesn't run in an initializer.
        self.exercises = exercises
        self.store = store
        writes = StoreWrites(store: store, ends: UnsavedEnds(defaults: defaults))
        (saves, saving) = Self.startSaving(through: writes)
        workoutSessionWrites = Self.startWritingWorkoutSessions(through: writes)
        writes.onLateWorkoutSession = { [weak self] in self?.catchUpHealth() }
        // Once whoever makes the session has set it up, its routine with it.
        Task { [weak self] in self?.followUpcoming() }
    }

    /// Every saved workout, the open one as it is now, in alphabetical order of the names they
    /// show.
    public var listed: [Workout] {
        saved.withOpen(current).alphabetical(by: namer)
    }

    /// Saves a change to the open workout, dropping a count whose set's measure it flips and,
    /// with the workout screen at rest, beginning the count due after it
    /// (`LiveWorkoutEvent.edited`).
    func save(_ workout: Workout) {
        send(.edited(workout, isOnTheWay: isScreenOnTheWay))
    }

    var isScreenOnTheWay: Bool {
        shownScreen?.isOnTheWay() == true
    }

    /// Opens the drawer, unless one in progress keeps it shut or a row's sheet has been asked for.
    public func openDrawer() {
        guard !isDrawerLocked, rowSheet == nil else { return }
        startShowingDrawer()
        isDrawerOpen = true
    }

    /// Opens a row's sheet, unless the drawer is open or a finger holds it. The drawer and a
    /// row's sheet keep each other out, whichever was asked for first: the sheet covers ++ only
    /// once it starts to rise, a frame or more after it is asked for, and a ++ in between, as
    /// when a created row's sheet came up on its own, opened the drawer under it; a swipe under
    /// way asks for the drawer as ++ does, and a sheet rising mid-swipe left the drawer drawn
    /// open under it.
    ///
    /// Only a row the open workout has, of an exercise not being deleted (`isDeleting(_:)`),
    /// opens: a row tapped as it left, its removal already stored, opened an empty sheet that
    /// kept the drawer shut until swiped down, and one whose delete is confirmed would show a
    /// form for an exercise on its way out. The same ask again keeps the opening already asked
    /// for, so a double tap doesn't build the rising sheet again.
    public func openRowSheet(_ sheet: RowSheet) {
        guard !isDrawerOpen, !isDrawerHeld, canOpenSheet(of: sheet.id) else { return }
        if let rowSheet, rowSheet.id == sheet.id,
           rowSheet.opensCustomizing == sheet.opensCustomizing,
           rowSheet.set == sheet.set, rowSheet.editsNote == sheet.editsNote
        {
            return
        }
        rowSheet = sheet
    }

    /// Whether a finger holds the drawer, as the edge swipe brings it in.
    public func holdDrawer(_ held: Bool) {
        if held {
            startShowingDrawer()
        }
        isDrawerHeld = held
    }

    /// Closes a row's sheet, saving a ruler's value still held in it. A ruler still coasting
    /// ends its own hold as it goes (`ValueRuler.onMotionChange(_:)`).
    public func closeRowSheet() {
        saveHeld()
        rowSheet = nil
    }

    /// Closes the drawer. During a trip (`show(_:after:throughDrawer:markWait:)`), its lead
    /// included, as at its end or as a tap beside the drawer or a swipe closes it, the place it
    /// was going to swaps in first.
    public func closeDrawer() {
        if let trip {
            endTrip(showing: trip.place)
            land(on: trip.place)
        }
        isDrawerOpen = false
    }

    /// Starts a workout session on `workout`, named as the workout shows now, when
    /// `canStart(on:)` allows it, on the screen showing it, at the root or pushed on the
    /// Workouts screen, so that screen's own Start plays: a pushed workout swapped for a fresh
    /// screen at the root cut to it, with none of Start's motion. Until the workout ends,
    /// nothing leaves a pushed one: its screen hides its back button, and `popWorkout()`
    /// refuses.
    ///
    /// The first set's "Start in" begins as the screen lands on it, and the workout's time
    /// starts as it ends (`landOnFirstSet`).
    public func start(on workout: Workout.ID, at now: Date = .now) {
        send(.start(workout), at: now)
    }

    /// The name the open workout shows, which its workout session keeps: empty for New workout.
    var shownName: String {
        namer.shownName(of: current) ?? ""
    }

    /// The one way the workout session changes: to what `write` stores, sent to be stored in the
    /// same call, so no change shows that a relaunch would lose. One saved in progress is the
    /// one running; one saved ended, or discarded, leaves none.
    func change(_ write: WorkoutSessionWrite) {
        switch write {
        case let .save(changed): workoutSession = changed.isInProgress ? changed : nil
        case .discard: workoutSession = nil
        }
        // A set's sheet changes the workout in progress, so it goes with it.
        if workoutSession == nil, rowSheet?.set != nil {
            rowSheet = nil
        }
        workoutSessionWrites.yield(.write(write))
        onWorkoutChange.forEach { $0(write) }
    }

    /// Pushes a saved workout onto the Workouts screen, or onto Routine from its order, where back
    /// returns, or, from `.workout`, at the root, as a launch does; marked opened, so a relaunch
    /// opens it. The open one shows
    /// as it is now, edits included, and is marked opened too: after a finish it is still the one
    /// held. One the store can't read, as with the phone's storage full, opens as it is listed.
    public func open(
        _ id: Workout.ID,
        weightUnit: WeightUnit,
        from place: Showing = .workouts,
    ) async {
        let pushed: Screen = switch place {
        case .routine: .routineWorkout
        case .workout: .workout
        case .workouts, .log, .finished: .pushedWorkout
        }
        await open(id, weightUnit: weightUnit, on: pushed)
    }

    /// `open(_:weightUnit:from:)`, on `pushed`.
    func open(_ id: Workout.ID, weightUnit: WeightUnit, on pushed: Screen) async {
        guard !isSwitching else { return }
        guard id != current.id else {
            show(current, on: pushed)
            await markOpened(id)
            return
        }
        guard let store else { return }
        await switchTo(pushing: pushed) {
            await markOpened(id)
            let read: Workout?
            do {
                read = try await writes.reading {
                    try await store.workout(id, weightUnit: weightUnit)
                }
            } catch {
                Logger.session.error("The workout didn't load: \(error)")
                read = saved.first { $0.id == id }
            }
            return withUnstored([read].compactMap(\.self)).first { $0.id == id }
        }
    }

    private func markOpened(_ id: Workout.ID, at now: Date = .now) async {
        await writes.land(.save(.opened) { try await $0.openWorkout(id, at: now) })
    }

    /// Lets the last edit land, then pushes the workout `next` gives, if any. An edit made while
    /// `next` runs lands before the next workout shows, too. A switch already under way takes
    /// the tap. Internal so a test can hold `next`.
    func switchTo(
        pushing pushed: Screen = .pushedWorkout,
        _ next: () async -> Workout?,
    ) async {
        guard !isSwitching else { return }
        isSwitching = true
        defer { isSwitching = false }
        await finishSaving()
        let workout = await next()
        await finishSaving()
        if let workout {
            show(workout, on: pushed)
        }
    }

    func show(_ workout: Workout, on shown: Screen = .pushedWorkout) {
        // The workout left stays in the list at its place, before its last save reads back.
        saved = saved.withOpen(current)
        // A workout put up during a trip ends it, or its late close would land over the workout.
        endTrip(showing: .workout)
        switches += 1
        launchPick = nil
        if workout.id != current.id {
            addExerciseFilter = ExerciseFilter()
        }
        opensAddExerciseOnShow = nil
        // Add exercise goes with the workout it was opened on, as at `popWorkout()`.
        addExercise = nil
        current = workout
        screen = shown
    }
}
