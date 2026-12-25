import Foundation
import Health
import SwiftData
import Synchronization
import Testing
@testable import Session
@testable import WorkoutStore

/// A Health whose access is set by the test, and which records each removal and save it takes.
/// As HealthKit does, it refuses a removal or save while the access isn't on.
final class FakeHealth: Sendable {
    struct SaveFailed: Error { }
    struct NotAllowed: Error { }

    let access: Mutex<HealthAccess>
    let accessReads = Mutex(0)
    let asks = Mutex(0)
    /// What Apple's sheet is answered with at an ask: Allow, unless set.
    let answer = Mutex(HealthAccess.on)
    /// Whether the next ask waits, Apple's sheet up, for `releaseAsk()`.
    let holdsNextAsk = Mutex(false)
    private let heldAskDone = Mutex<CheckedContinuation<Void, Never>?>(nil)
    private let heldAsks: AsyncStream<Void>
    private let heldAsk: AsyncStream<Void>.Continuation
    /// The workout sessions of each removal.
    let removals = Mutex<[[WorkoutSession.ID]]>([])
    /// The workout sessions Health holds a workout tagged for, as saves and removals leave them.
    let inHealth = Mutex<Set<WorkoutSession.ID>>([])
    /// Whether removals throw, with access on.
    let refusesRemovals = Mutex(false)
    /// Each workout saved, with the finished workout sessions the store held as it was.
    let saves = Mutex<[(workout: HealthWorkout, stored: [WorkoutSession.ID])]>([])
    /// Each workout session a save was tried for, saved or not.
    let attempts = Mutex<[WorkoutSession.ID]>([])
    /// Workout sessions whose saves throw, with access on, for as long as they are here.
    let fails = Mutex<Set<WorkoutSession.ID>>([])
    /// Whether the next access read, having read the access, waits for `releaseRead()`.
    let holdsNextRead = Mutex(false)
    private let readGate = DispatchSemaphore(value: 0)
    private let heldReads: AsyncStream<Void>
    private let heldRead: AsyncStream<Void>.Continuation
    /// Whether saves hand back no id, as Health does with the phone locked.
    let returnsNoID = Mutex(false)
    /// Whether reading heart rate was never asked for; an ask clears it.
    let asksForHeartRate = Mutex(false)
    /// What it holds, or nil to throw at a read.
    let heartRates = Mutex<[HeartRate]?>([])
    /// Whether asking to attach heart rate would bring Apple's sheet up.
    let asksToAttachHeartRate = Mutex(false)
    /// How many times Apple's sheet for heart rate came up.
    let heartRateAsks = Mutex(0)
    /// Whether that sheet is answered with Allow; swiped away, it stays unanswered.
    let allowsHeartRate = Mutex(true)
    /// Whether the person lets heart rate be attached.
    let attachesHeartRate = Mutex(true)
    /// Whether a save with heart rate to attach throws, leaving the workout behind.
    let refusesHeartRate = Mutex(false)
    /// When each reading attached was, for each workout saved.
    let attached = Mutex<[[Date]]>([])
    /// How many workouts Health holds for each workout session.
    let copies = Mutex<[WorkoutSession.ID: Int]>([:])
    /// The stretch of each read.
    let heartRateReads = Mutex<[DateInterval]>([])
    /// The person's zones, or nil to throw at a read.
    let heartRateZones = Mutex<[HeartRateRange]?>([])
    /// Whether the next save waits for `release()`.
    let holdsNext = Mutex(false)
    private let held = Mutex<CheckedContinuation<Void, Never>?>(nil)
    private let heldSaves: AsyncStream<Void>
    private let heldSave: AsyncStream<Void>.Continuation
    private let store: Store?

    init(_ access: HealthAccess, store: Store? = nil) {
        self.access = Mutex(access)
        self.store = store
        (heldSaves, heldSave) = AsyncStream.makeStream()
        (heldReads, heldRead) = AsyncStream.makeStream()
        (heldAsks, heldAsk) = AsyncStream.makeStream()
    }

    /// Returns once an ask is held.
    func askHeld() async {
        var held = heldAsks.makeAsyncIterator()
        _ = await held.next()
    }

    /// Answers the held ask with `answer`.
    func releaseAsk() {
        heldAskDone.withLock {
            $0?.resume()
            $0 = nil
        }
    }

    /// Returns once an access read is held.
    func readHeld() async {
        var held = heldReads.makeAsyncIterator()
        _ = await held.next()
    }

    /// Lets the held read return what it read.
    func releaseRead() {
        readGate.signal()
    }

    var savedIDs: [WorkoutSession.ID] {
        saves.withLock { $0.map(\.workout.id) }
    }

    /// Returns once a save is held.
    func saveHeld() async {
        var held = heldSaves.makeAsyncIterator()
        _ = await held.next()
    }

    func release() {
        held.withLock {
            $0?.resume()
            $0 = nil
        }
    }

    private nonisolated func takesHold() -> Bool {
        holdsNext.withLock { holds in
            defer { holds = false }
            return holds
        }
    }

    private nonisolated func allowed() throws {
        guard access.withLock({ $0 }) == .on else { throw NotAllowed() }
    }

    var client: HealthClient {
        HealthClient(
            access: {
                self.accessReads.withLock { $0 += 1 }
                let access = self.access.withLock { $0 }
                let holds = self.holdsNextRead.withLock { holds in
                    defer { holds = false }
                    return holds
                }
                if holds {
                    // `access` is synchronous, as HealthKit's is, so the held read blocks its
                    // thread, which is off the main actor (`HealthSaving.refreshed()`).
                    self.heldRead.yield()
                    self.readGate.wait()
                }
                return access
            },
            ask: {
                self.asks.withLock { $0 += 1 }
                if self.holdsNextAsk.withLock({ holds in
                    defer { holds = false }
                    return holds
                }) {
                    await withCheckedContinuation { done in
                        self.heldAskDone.withLock { $0 = done }
                        self.heldAsk.yield()
                    }
                }
                let answer = self.answer.withLock { $0 }
                self.access.withLock { $0 = answer }
            },
            remove: { ids in
                try self.allowed()
                if self.refusesRemovals.withLock({ $0 }) {
                    throw SaveFailed()
                }
                self.removals.withLock { $0.append(ids) }
                self.inHealth.withLock { $0.subtract(ids) }
                self.copies.withLock { copies in
                    for id in ids {
                        copies[id] = nil
                    }
                }
            },
            save: { workout, attachingHeartRate in
                try self.allowed()
                self.attempts.withLock { $0.append(workout.id) }
                if self.takesHold() {
                    await withCheckedContinuation { done in
                        self.held.withLock { $0 = done }
                        self.heldSave.yield()
                    }
                }
                if self.fails.withLock({ $0.contains(workout.id) }) {
                    throw SaveFailed()
                }
                let window = DateInterval(start: workout.start, end: workout.end)
                // One it can't read, as with the phone locked, saves without.
                let attached = attachingHeartRate
                    ? self.heartRates.withLock { $0 ?? [] }.filter { window.contains($0.at) } : []
                if !attached.isEmpty, self.refusesHeartRate.withLock({ $0 }) {
                    // It may leave the workout behind: the worst case for a second save.
                    self.copies.withLock { $0[workout.id, default: 0] += 1 }
                    throw HeartRateRefused()
                }
                self.copies.withLock { $0[workout.id, default: 0] += 1 }
                self.attached.withLock { $0.append(attached.map(\.at)) }
                let stored = try await self.store?.finishedWorkoutSessions() ?? []
                self.saves.withLock { $0.append((workout, stored.map(\.id))) }
                self.inHealth.withLock { _ = $0.insert(workout.id) }
                return HealthSaved(
                    id: self.returnsNoID.withLock { $0 } ? nil : UUID(),
                    heartRateEnd: attached.last?.at,
                )
            },
            asksForHeartRate: { self.asksForHeartRate.withLock { $0 } },
            askForHeartRate: {
                self.heartRateAsks.withLock { $0 += 1 }
                self.asksForHeartRate.withLock { $0 = false }
                if self.allowsHeartRate.withLock({ $0 }) {
                    self.asksToAttachHeartRate.withLock { $0 = false }
                    self.attachesHeartRate.withLock { $0 = true }
                }
            },
            asksToAttachHeartRate: { self.asksToAttachHeartRate.withLock { $0 } },
            attachesHeartRate: { self.attachesHeartRate.withLock { $0 } },
            heartRates: { window in
                self.heartRateReads.withLock { $0.append(window) }
                guard let heartRates = self.heartRates.withLock({ $0 }) else { throw SaveFailed() }
                return heartRates
            },
            heartRateZones: {
                guard let zones = self.heartRateZones.withLock({ $0 }) else { throw SaveFailed() }
                return zones
            },
        )
    }
}

/// One in-memory store and one device's defaults, whose sessions are launches of the app over
/// them.
struct HealthFixture {
    let container: ModelContainer
    let defaults: UserDefaults
    private let device: DeviceDefaults

    init() throws {
        container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
        device = DeviceDefaults()
        defaults = try #require(UserDefaults(suiteName: device.name))
    }

    static func at(_ seconds: Double) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }

    func store() -> Store {
        Store(modelContainer: container)
    }

    /// A session as launched over the store, showing `workout`; with `hasStore` false, as when
    /// the store didn't open.
    func launched(
        _ health: FakeHealth,
        workout: Workout = Workout(),
        exercises: ExerciseList = .builtIn,
        hasStore: Bool = true,
    ) -> AppSession {
        AppSession(
            workout: workout,
            exercises: exercises,
            store: hasStore ? store() : nil,
            namer: .muscleGroupsOnly,
            health: HealthSaving(client: health.client, defaults: defaults),
            defaults: defaults,
        )
    }

    /// A finished workout stored as Log holds it, from `start` to `end`.
    @discardableResult
    func seedFinished(
        _ start: Double,
        _ end: Double,
        pausedSeconds: Double = 0,
    ) async throws -> WorkoutSession {
        let finished = WorkoutSession(
            workoutID: UUID(),
            workoutName: "Upper",
            startedAt: Self.at(start),
            pausedSeconds: pausedSeconds,
        ).finishing(at: Self.at(end))
        try await store().save(finished)
        return finished
    }
}

/// A defaults domain of the test's own, on disk as a device's is, removed once the test is done.
private final class DeviceDefaults: Sendable {
    let name = "HealthFixture.\(UUID().uuidString)"

    deinit {
        UserDefaults(suiteName: name)?.removePersistentDomain(forName: name)
    }
}

extension AppSession {
    /// A catch-up, run to its end.
    func caughtUpHealth() async {
        catchUpHealth()
        await healthJobsLanded()
    }
}
