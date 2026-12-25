import Foundation
import Health
import Observation
import OSLog
import WorkoutStore

/// Saving finished workouts to Apple Health, and reading heart rate from it
/// (`heartRate(over:)`): whether the system lets the app save, which Settings
/// shows, and the ask, removals, and saves the session makes (`AppSession.askToSaveToHealth()`,
/// `AppSession.catchUpHealth()`). Nothing here reads HealthKit until it is first used, so none
/// of it runs on the way to the app's first frame.
@Observable
public final class HealthSaving {
    /// As of the last read; nil until the first.
    public private(set) var access: HealthAccess?
    /// Whether asking to read heart rate would bring Apple's sheet up, as of the last read
    /// (`refreshAsksForHeartRate()`).
    public internal(set) var asksForHeartRate = false
    /// The person's heart rate zones, the easiest first, as of the last read
    /// (`refreshHeartRateZones()`); empty with none, or where it failed.
    public internal(set) var heartRateZones: [HeartRateRange] = []
    /// Told each change to `access`, for the Watch (`PhoneLink.tellHealth(_:)`).
    @ObservationIgnored var onAccess: ((HealthAccess) -> Void)?
    /// Told each change to `heartRateZones`, for the Watch, which has only the beats a minute they
    /// came to (`PhoneLink`).
    @ObservationIgnored var onHeartRateZones: (() -> Void)?
    @ObservationIgnored let client: HealthClient
    /// Counts the reads begun, so a read that comes back after a later one began is dropped.
    @ObservationIgnored private var readsBegun = 0
    @ObservationIgnored var isAsking = false
    /// The workout sessions deleted from Log whose Health workout is owed a removal, the oldest
    /// first, kept in `defaults` as their uuids so a relaunch still makes them. None is ever
    /// dropped unmade: a dropped one would leave its workout in Health for good.
    @ObservationIgnored private(set) var removalsOwed: [WorkoutSession.ID]
    /// The removals owed since the last `removalsToSettle()`, listed already or not: their
    /// delete may land after that read's settle looks, so it never drops them. In memory only,
    /// as nothing is mid-settle across a relaunch.
    @ObservationIgnored private var owedSinceRead: Set<WorkoutSession.ID> = []
    @ObservationIgnored let defaults: UserDefaults

    /// Where the prompt on Log that asks to sync to Apple Health stands on this device: nil
    /// until the first finish since the prompt came to the app, whatever Health's access was
    /// then. Kept on the device, not in the store, as Health's answer is the device's: a
    /// dismissal synced to another device would hide the prompt where Apple's sheet was never
    /// shown.
    private(set) var offer: Offer?

    enum Offer: String {
        /// A workout was finished since the prompt came to the app, and it wasn't dismissed,
        /// whatever Health's access was then. It shows whenever Health reads as never asked
        /// (`prompt(logHoldsWorkout:)`): not while it is answered, but again if the answer is
        /// undone, as by resetting the phone's privacy settings.
        case offered
        /// Dismissed with its ×: the prompt never shows again, and Apple's sheet is left
        /// unspent.
        case declined
    }

    /// The note that takes the prompt's place on Log for a moment, saying where syncing can be
    /// turned on later; nil while none shows. In memory only: after a relaunch it is gone.
    private(set) var note: HealthPrompt.Note?

    /// The key the removals owed are kept under, for a reset.
    public static let removalsKey = "healthRemovalsOwed"
    /// The key Log's prompt's offer is kept under.
    static let offerKey = "healthOffer"
    /// Whether the Watch app has ever sent this phone a heart rate (`noteWatchHeartRate()`).
    public static let watchHeartRateKey = "watchSentHeartRate"
    /// The key the workouts still waiting for their heart rate are kept under.
    static let heartRateWaitsKey = "healthHeartRateWaits"
    /// Whether the app has asked by itself to attach heart rate (`askToAttach(while:)`).
    static let askedToAttachKey = "healthAskedToAttachHeartRate"
    /// Every key this keeps on the device, for a reset.
    public static let keys = [
        removalsKey, offerKey, watchHeartRateKey, heartRateWaitsKey, askedToAttachKey,
    ]

    public init(client: HealthClient, defaults: UserDefaults = .standard) {
        self.client = client
        self.defaults = defaults
        removalsOwed = (defaults.stringArray(forKey: Self.removalsKey) ?? [])
            .compactMap(UUID.init(uuidString:))
        offer = defaults.string(forKey: Self.offerKey).flatMap(Offer.init(rawValue:))
    }

    /// Makes the prompt's offer at a finish, the first since the app kept one, whatever the access
    /// then. Whether it shows is the access's to say (`prompt(logHoldsWorkout:)`): not while
    /// Health is answered or not on the device.
    func offerAtFinish() {
        guard offer == nil else { return }
        keepOffer(.offered)
    }

    /// The prompt's ×: it goes for good, its note in its place; Settings' row still asks.
    public func declineOffer() {
        keepOffer(.declined)
        note = .dismissed
    }

    /// Shows the note for a Don't Allow answered from the prompt.
    func noteDenied() {
        note = .denied
    }

    /// The note's OK, its fill run out, or Log left: it goes.
    public func endNote() {
        note = nil
    }

    private func keepOffer(_ offer: Offer) {
        self.offer = offer
        defaults.set(offer.rawValue, forKey: Self.offerKey)
    }

    /// Reads the access, as Settings opens or after a trip to the system's settings.
    public func refresh() {
        readsBegun += 1
        keepAccess(client.access())
    }

    /// Reads the access off the main actor, as a catch-up does, so HealthKit's answer never
    /// holds up a frame. An answer overtaken by a later read, as after the person allowed
    /// saving, is dropped: it would show saving off with saving on.
    func refreshed() async {
        readsBegun += 1
        let read = readsBegun
        let answer = await Self.read(client)
        guard read == readsBegun else { return }
        keepAccess(answer)
    }

    /// Written only when the answer changes: Log and Settings read the access in their bodies,
    /// and a write of the same answer at each catch-up would redraw them.
    private func keepAccess(_ answer: HealthAccess) {
        guard answer != access else { return }
        access = answer
        onAccess?(answer)
    }

    @concurrent
    nonisolated static func read(_ client: HealthClient) async -> HealthAccess {
        client.access()
    }

    /// Brings up Apple's sheet, then reads what was answered and returns it. Only the session
    /// asks (`AppSession.askToSaveToHealth()`, `AppSession.syncFromPrompt()`), and follows every
    /// answer with a catch-up. One at a time: an ask while one is out, as from a double tap,
    /// does nothing and returns nil.
    @discardableResult
    func ask() async -> HealthAccess? {
        guard !isAsking else { return nil }
        isAsking = true
        defer { isAsking = false }
        do {
            try await client.ask()
        } catch {
            Logger.session.error("Apple Health's ask didn't come up: \(error)")
        }
        refresh()
        return access
    }

    /// Removes every workout the app saved for the workout sessions `ids` (`HealthClient.remove`).
    func remove(_ ids: [WorkoutSession.ID]) async throws {
        try await client.remove(ids)
    }

    /// Whether a removal is owed for the workout session `id`: deleted from Log, so never saved.
    func owesRemoval(of id: WorkoutSession.ID) -> Bool {
        removalsOwed.contains(id)
    }

    /// Keeps a removal owed for the workout session `id`, on the device, before its delete is
    /// sent; none while Health was never asked or isn't on the device, as nothing of it can be
    /// there. With the access not yet read, one is kept.
    func oweRemoval(of id: WorkoutSession.ID) {
        forgetHeartRateWait(of: id)
        guard access != .notAsked, access != .unavailable else { return }
        owedSinceRead.insert(id)
        guard !owesRemoval(of: id) else { return }
        keepRemovals(removalsOwed + [id])
    }

    /// The removals owed now, for a catch-up to settle once every delete sent so far has
    /// landed (`settle(_:held:)`).
    func removalsToSettle() -> [WorkoutSession.ID] {
        owedSinceRead = []
        return removalsOwed
    }

    /// Of `removals`, from `removalsToSettle()`, drops those whose workout the store still
    /// `held`, as their delete never landed, unless owed again since the read: that delete is
    /// still to land, and the catch-up it asked for settles it. Returns those whose delete
    /// landed, to make.
    func settle(
        _ removals: [WorkoutSession.ID],
        held: Set<WorkoutSession.ID>,
    ) -> [WorkoutSession.ID] {
        forgetRemovals(of: held.subtracting(owedSinceRead))
        return removals.filter { !held.contains($0) }
    }

    /// Drops the removals owed for `ids` without making them.
    func forgetRemovals(of ids: Set<WorkoutSession.ID>) {
        keepRemovals(removalsOwed.filter { !ids.contains($0) })
    }

    /// Removes from Health, in one call, the workouts saved for `ids`, then stops owing them.
    /// Throws, owing them still, when Health refuses.
    func makeRemovals(_ ids: [WorkoutSession.ID]) async throws {
        try await client.remove(ids)
        forgetRemovals(of: Set(ids))
    }

    /// Written only when the list changes.
    private func keepRemovals(_ owed: [WorkoutSession.ID]) {
        guard owed != removalsOwed else { return }
        removalsOwed = owed
        if owed.isEmpty {
            defaults.removeObject(forKey: Self.removalsKey)
        } else {
            defaults.set(owed.map(\.uuidString), forKey: Self.removalsKey)
        }
    }

    /// Saves `workout` to Health, with the heart rate Health has over it or, should Health refuse
    /// that or the person not allow it, without, returning Health's id for it, or nil when Health
    /// saved it and handed none
    /// back (`HealthClient.save`). Throws when it didn't save, as when the system no longer lets
    /// the app. One saved short of its heart rate waits for the rest (`HeartRateWait`).
    func save(_ workout: HealthWorkout) async throws -> UUID? {
        let saved: HealthSaved
        do {
            saved = try await client.save(workout, Self.attaches(client))
        } catch is HeartRateRefused {
            try await client.remove([workout.id])
            saved = try await client.save(workout, false)
        }
        noteHeartRate(of: workout, savedThrough: saved.heartRateEnd)
        return saved.id
    }
}
