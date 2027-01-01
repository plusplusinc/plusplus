#if os(iOS)
import Testing
import UIKit
@testable import DesignSystem

/// Where a row dragged from its menu is held: by the point pressed, however far the finger moved
/// before the menu gave way to the drag. Held from where the drag began, the card trailed the
/// finger by that much for the rest of it.
@MainActor
struct RailMenuDragTests {
    private final class Drags {
        var rowTop: CGFloat = 100
        var phases: [(phase: RailDrag.Phase, finger: RailDrag.Finger)] = []
    }

    private let drags = Drags()
    private let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
    private let anchor = RailMenuDrag<Int>.Anchor(frame: CGRect(
        x: 0,
        y: 0,
        width: 400,
        height: 800,
    ))

    private func coordinator(drags moves: Bool = true) -> RailMenuDrag<Int>.Coordinator {
        let coordinator = RailMenuDrag<Int>.Coordinator(rail: RailMenuDrag(
            isEnabled: true,
            drags: moves,
            scrollTop: { 0 },
            row: { [drags] _ in
                (1, CGRect(x: 0, y: drags.rowTop, width: 400, height: 60))
            },
            top: { [drags] _ in drags.rowTop },
            items: { _ in [] },
            onMenu: { _ in },
            onPhase: { [drags] _, phase, finger in drags.phases.append((phase, finger)) },
        ))
        scroll.addSubview(anchor)
        coordinator.install(from: anchor)
        return coordinator
    }

    private func interaction() throws -> UIDragInteraction {
        try #require(scroll.interactions.lazy.compactMap { $0 as? UIDragInteraction }.first)
    }

    @Test
    func `a row is held by the point pressed, however far the finger moved since`() throws {
        let coordinator = coordinator()
        let interaction = try interaction()
        let session = DragSession(at: CGPoint(x: 200, y: 120))
        #expect(coordinator.dragInteraction(interaction, itemsForBeginning: session).count == 1)
        session.place.y = 200
        coordinator.dragInteraction(interaction, sessionDidMove: session)
        drags.phases = []
        // The rows have moved up meanwhile, as a rest's end moves them.
        drags.rowTop = 90
        coordinator.dragInteraction(interaction, sessionWillBegin: session)
        #expect(drags.phases.map(\.phase) == [.began, .changed])
        #expect(drags.phases.first?.finger.inRail == 110)
        #expect(drags.phases.last?.finger.inRail == 200)
    }

    @Test
    func `a second finger's hold during a drag takes nothing from the row held`() throws {
        let coordinator = coordinator()
        let interaction = try interaction()
        let first = DragSession(at: CGPoint(x: 200, y: 120))
        _ = coordinator.dragInteraction(interaction, itemsForBeginning: first)
        coordinator.dragInteraction(interaction, sessionWillBegin: first)
        let second = DragSession(at: CGPoint(x: 200, y: 400))
        #expect(coordinator.dragInteraction(interaction, itemsForBeginning: second).isEmpty)
        coordinator.dragInteraction(interaction, session: first, willEndWith: .cancel)
        #expect(drags.phases.last?.phase == .ended)
        #expect(coordinator.dragInteraction(interaction, itemsForBeginning: second).count == 1)
    }

    @Test
    func `a row that can't move is not dragged`() throws {
        _ = coordinator(drags: false)
        #expect(try !interaction().isEnabled)
    }
}

/// A drag with the finger at `place`.
@MainActor
private final class DragSession: NSObject, @MainActor UIDragSession {
    var place: CGPoint
    var items: [UIDragItem] = []
    var localContext: Any?
    let allowsMoveOperation = true
    let isRestrictedToDraggingApplication = true

    init(at place: CGPoint) {
        self.place = place
    }

    func location(in _: UIView) -> CGPoint {
        place
    }

    func hasItemsConforming(toTypeIdentifiers _: [String]) -> Bool {
        false
    }

    func canLoadObjects(ofClass _: any NSItemProviderReading.Type) -> Bool {
        false
    }
}
#endif
