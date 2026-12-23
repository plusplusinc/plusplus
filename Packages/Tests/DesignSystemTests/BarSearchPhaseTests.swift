import SwiftUI
import Testing
@testable import DesignSystem

/// The order a bar's search opens and closes in, stepped with no real time. What each phase looks
/// like is `ExerciseListSnapshotTests`' and `BarSearchTitleTests`'; how it moves shows only in a
/// recording.
@Suite("Bar search phase")
struct BarSearchPhaseTests {
    /// The waits between a sequence's steps, each held until all are let go.
    private final class Waits {
        private var held: [CheckedContinuation<Void, Never>] = []

        func hold(_: Duration) async {
            await withCheckedContinuation { held.append($0) }
        }

        func letGo() {
            let ended = held
            held = []
            ended.forEach { $0.resume() }
        }
    }

    /// A search whose waits end only when a test says so, recording each phase it shows.
    private final class Search {
        private(set) var shown: [BarSearchPhase] = []
        private(set) var arrivals = 0
        var phase: BarSearchPhase {
            didSet { shown.append(phase) }
        }

        private let spansAlways: Bool
        private let reduceMotion: Bool
        private let waits = Waits()
        private let sequence: BarSearchSequence

        init(_ phase: BarSearchPhase, spansAlways: Bool = false, reduceMotion: Bool = false) {
            self.phase = phase
            self.spansAlways = spansAlways
            self.reduceMotion = reduceMotion
            sequence = BarSearchSequence(sleep: waits.hold)
        }

        private var binding: Binding<BarSearchPhase> {
            Binding { self.phase } set: { self.phase = $0 }
        }

        func open() {
            sequence.play(
                BarSearchStep.opening(
                    from: phase,
                    spansAlways: spansAlways,
                    reduceMotion: reduceMotion,
                ),
                on: binding,
                onArrive: { self.arrivals += 1 },
            )
        }

        func close() {
            sequence.play(BarSearchStep.closing(reduceMotion: reduceMotion), on: binding)
        }

        /// Ends every wait there is, a sequence's that was taken over included, and lets what
        /// follows run up to its next wait.
        func endWaits() async {
            await turns()
            waits.letGo()
            await turns()
        }

        private func turns() async {
            for _ in 0 ..< 10 {
                await Task.yield()
            }
        }
    }

    @Test("On a pushed screen the item spans the bar, then the field arrives, then rests")
    func opens() async {
        let search = Search(.closed)
        search.open()
        await search.endWaits()
        #expect(search.shown == [.spanning], "The field waits for the update that spans the bar")
        search.open()
        #expect(search.shown == [.spanning, .arriving])
        #expect(search.arrivals == 1)
        await search.endWaits()
        #expect(search.shown == [.spanning, .arriving, .open])
        #expect(search.arrivals == 1)
    }

    @Test("Beside a leading button, where the item spans the bar always, the field arrives at once")
    func opensBesideLeading() async {
        let search = Search(.closed, spansAlways: true)
        search.open()
        #expect(search.shown == [.arriving])
        await search.endWaits()
        #expect(search.shown == [.arriving, .open])
    }

    @Test("The field meets the button, then goes, then the bar has its title back")
    func closes() async {
        let search = Search(.open)
        search.close()
        #expect(search.shown == [.meeting])
        await search.endWaits()
        #expect(search.shown == [.meeting, .closing])
        await search.endWaits()
        #expect(search.shown == [.meeting, .closing, .closed])
    }

    @Test("With Reduce Motion the field goes with no meeting")
    func closesWithReduceMotion() async {
        let search = Search(.open, reduceMotion: true)
        search.close()
        #expect(search.shown == [.closing])
        await search.endWaits()
        #expect(search.shown == [.closing, .closed])
    }

    @Test("Opened while it closes, the field comes back, and the close never finishes")
    func opensDuringClose() async {
        let search = Search(.open)
        search.close()
        await search.endWaits()
        search.open()
        #expect(search.shown == [.meeting, .closing, .arriving])
        await search.endWaits()
        await search.endWaits()
        #expect(search.shown == [.meeting, .closing, .arriving, .open])
    }

    @Test("Closed while the field arrives, it goes, and the open never finishes")
    func closesDuringOpen() async {
        let search = Search(.spanning)
        search.open()
        search.close()
        await search.endWaits()
        await search.endWaits()
        #expect(search.shown == [.arriving, .meeting, .closing, .closed])
    }

    @Test("A close asked for twice, as a tap on the X asks, plays once")
    func closesOnce() async {
        let search = Search(.open)
        search.close()
        search.close()
        await search.endWaits()
        await search.endWaits()
        await search.endWaits()
        #expect(search.shown == [.meeting, .meeting, .closing, .closed])
    }

    @Test("Closed by its host while the field arrives, it stays closed")
    func staysClosedByHost() async {
        let search = Search(.spanning)
        search.open()
        search.phase = .closed
        await search.endWaits()
        #expect(search.shown == [.arriving, .closed])
    }

    @Test(
        "The bar's title and the item's copy swap with no motion, the field away",
        arguments: [false, true],
    )
    func swapsTitlesAtRest(reduceMotion: Bool) {
        let opening = BarSearchStep.opening(
            from: .closed,
            spansAlways: false,
            reduceMotion: reduceMotion,
        ) + BarSearchStep.opening(
            from: .spanning,
            spansAlways: false,
            reduceMotion: reduceMotion,
        )
        let steps = opening + BarSearchStep.closing(reduceMotion: reduceMotion)
        var phase = BarSearchPhase.closed
        var swaps = 0
        for step in steps {
            if step.phase.spansBar != phase.spansBar {
                swaps += 1
                #expect(step.animation == nil, "\(phase) to \(step.phase) moves")
                #expect(!phase.showsField && !step.phase.showsField)
            }
            phase = step.phase
        }
        #expect(phase == .closed)
        #expect(swaps == 2, "The title goes once and comes back once")
    }
}
