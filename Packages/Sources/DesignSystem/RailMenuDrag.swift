import SwiftUI

/// One choice in the menu a held row opens (`Rail`).
public struct RailMenuItem: Identifiable {
    public let title: String
    public let systemImage: String
    public let isDestructive: Bool
    public let action: () -> Void

    public var id: String {
        title
    }

    public init(
        _ title: String,
        systemImage: String,
        isDestructive: Bool = false,
        action: @escaping () -> Void,
    ) {
        self.title = title
        self.systemImage = systemImage
        self.isDestructive = isDestructive
        self.action = action
    }
}

#if os(iOS)
import UIKit

/// A hold on a row's content that opens its menu, and, moved before the finger lifts, closes the
/// menu and drags the row.
///
/// The system hands a hold over from a context menu to a drag only between its own two
/// interactions on one view, so this puts both on the scroll view the rail is in, which is what a
/// touch on a row reaches. The drag shows no preview and carries nothing anywhere: it only says
/// where the finger is, and the rail draws its own card and gap from that.
///
/// It is a view behind the rail, not a gesture on it: SwiftUI makes a gesture's recognizer as the
/// first touch comes down, too late for that touch to open a menu. Its bounds are the rail's space.
///
/// The system decides which a finger moving on from the hold does, as in Reminders: into the menu,
/// it picks from it; away from it, or back out of it, it drags.
struct RailMenuDrag<RowID: Hashable>: UIViewRepresentable {
    var isEnabled: Bool
    /// Whether the rows move: where not, a hold opens the menu alone.
    var drags: Bool
    /// The top of the scroll view's space on the screen.
    var scrollTop: () -> CGFloat
    /// The row whose content is at a point in the rail's space, and its frame there.
    var row: (CGPoint) -> (id: RowID, frame: CGRect)?
    /// The top of a row in the rail's space.
    var top: (RowID) -> CGFloat?
    var items: (RowID) -> [RailMenuItem]
    /// Told as a menu opens and once it has gone.
    var onMenu: (Bool) -> Void
    var onPhase: (RowID, RailDrag.Phase, RailDrag.Finger) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(rail: self)
    }

    func makeUIView(context: Context) -> Anchor {
        let anchor = Anchor()
        anchor.isUserInteractionEnabled = false
        anchor
            .onMove = { [weak coordinator = context.coordinator] in coordinator?.install(from: $0) }
        return anchor
    }

    func updateUIView(_: Anchor, context: Context) {
        context.coordinator.rail = self
        context.coordinator.enableDrag()
    }

    static func dismantleUIView(_: Anchor, coordinator: Coordinator) {
        coordinator.uninstall()
    }

    final class Anchor: UIView {
        var onMove: ((Anchor) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil {
                onMove?(self)
            }
        }
    }

    final class Coordinator: NSObject, UIContextMenuInteractionDelegate, UIDragInteractionDelegate {
        var rail: RailMenuDrag
        private weak var anchor: Anchor?
        private weak var host: UIView?
        private var held: RowID?
        /// Whether a drag is under way, when another finger's hold opens and lifts nothing: what
        /// is held here is one row.
        private var isDragging = false
        /// Where the finger came down: how far below the row's top, which the card keeps under the
        /// finger, and where in the scroll view.
        private var press = (inRow: CGFloat.zero, inScrollView: CGFloat.zero)
        private var lastFinger = RailDrag.Finger(inRail: 0, inScrollView: 0)
        private lazy var menu = UIContextMenuInteraction(delegate: self)
        private lazy var drag = UIDragInteraction(delegate: self)

        init(rail: RailMenuDrag) {
            self.rail = rail
        }

        func install(from anchor: Anchor) {
            self.anchor = anchor
            var view = anchor.superview
            while let here = view, !(here is UIScrollView) {
                view = here.superview
            }
            guard let view, view !== host else { return }
            uninstall()
            host = view
            enableDrag()
            view.addInteraction(menu)
            view.addInteraction(drag)
        }

        /// On an iPhone it is off until told.
        func enableDrag() {
            drag.isEnabled = rail.isEnabled && rail.drags
        }

        func uninstall() {
            host?.removeInteraction(menu)
            host?.removeInteraction(drag)
            host = nil
        }

        private func inRail(_ point: CGPoint, of view: UIView?) -> CGPoint {
            anchor?.convert(point, from: view) ?? point
        }

        private func finger(_ point: CGPoint, of view: UIView?) -> RailDrag.Finger {
            let global = view?.convert(point, to: nil) ?? point
            return RailDrag.Finger(
                inRail: inRail(point, of: view).y,
                inScrollView: global.y - rail.scrollTop(),
            )
        }

        // MARK: The menu

        func contextMenuInteraction(
            _ interaction: UIContextMenuInteraction,
            configurationForMenuAtLocation location: CGPoint,
        ) -> UIContextMenuConfiguration? {
            guard rail.isEnabled, !isDragging,
                  let row = rail.row(inRail(location, of: interaction.view))
            else { return nil }
            let items = rail.items(row.id)
            guard !items.isEmpty else { return nil }
            return UIContextMenuConfiguration(
                identifier: NSValue(cgPoint: location),
                previewProvider: nil,
            ) { _ in
                UIMenu(children: items.map { item in
                    UIAction(
                        title: item.title,
                        image: UIImage(systemName: item.systemImage),
                        attributes: item.isDestructive ? .destructive : [],
                    ) { _ in item.action() }
                })
            }
        }

        func contextMenuInteraction(
            _ interaction: UIContextMenuInteraction,
            configuration _: UIContextMenuConfiguration,
            highlightPreviewForItemWithIdentifier identifier: any NSCopying,
        ) -> UITargetedPreview? {
            guard let view = interaction.view, let at = (identifier as? NSValue)?.cgPointValue
            else { return nil }
            return picture(ofRowAt: at, in: view)
        }

        func contextMenuInteraction(
            _: UIContextMenuInteraction,
            willDisplayMenuFor _: UIContextMenuConfiguration,
            animator _: any UIContextMenuInteractionAnimating?,
        ) {
            rail.onMenu(true)
        }

        /// Once it has gone rather than as it goes, by when a drag it gave way to has begun, so
        /// the row is held throughout.
        func contextMenuInteraction(
            _: UIContextMenuInteraction,
            willEndFor _: UIContextMenuConfiguration,
            animator: any UIContextMenuInteractionAnimating?,
        ) {
            guard let animator else { return rail.onMenu(false) }
            animator.addCompletion { [weak self] in self?.rail.onMenu(false) }
        }

        /// A copy of the row at a point, on the screen's own color, over the row.
        private func picture(ofRowAt at: CGPoint, in view: UIView) -> UITargetedDragPreview? {
            let point = inRail(at, of: view)
            guard let row = rail.row(point) else { return nil }
            // The rail isn't scaled, so a distance in it is one in the view.
            let frame = row.frame.offsetBy(dx: at.x - point.x, dy: at.y - point.y)
            guard let copy = view.resizableSnapshotView(
                from: frame,
                afterScreenUpdates: false,
                withCapInsets: .zero,
            ) else { return nil }
            let parameters = UIDragPreviewParameters()
            parameters.backgroundColor = UIColor(Color.pp(.background))
            parameters.visiblePath = UIBezierPath(
                roundedRect: copy.bounds,
                cornerRadius: Radius.key,
            )
            let center = CGPoint(x: frame.midX, y: frame.midY)
            return UITargetedDragPreview(
                view: copy,
                parameters: parameters,
                target: UIDragPreviewTarget(container: view, center: center),
            )
        }

        // MARK: The drag

        func dragInteraction(
            _ interaction: UIDragInteraction,
            itemsForBeginning session: any UIDragSession,
        ) -> [UIDragItem] {
            guard !isDragging, let view = interaction.view,
                  let row = rail.row(inRail(session.location(in: view), of: view))
            else { return [] }
            held = row.id
            lastFinger = finger(session.location(in: view), of: view)
            press = (lastFinger.inRail - row.frame.minY, lastFinger.inScrollView)
            let item = UIDragItem(itemProvider: NSItemProvider())
            // Under way, the rail draws the row as its own card, so the system's copy is empty.
            item.previewProvider = {
                let parameters = UIDragPreviewParameters()
                parameters.backgroundColor = .clear
                parameters.shadowPath = UIBezierPath()
                let empty = UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
                return UIDragPreview(view: empty, parameters: parameters)
            }
            return [item]
        }

        func dragInteraction(
            _ interaction: UIDragInteraction,
            previewForLifting _: UIDragItem,
            session: any UIDragSession,
        ) -> UITargetedDragPreview? {
            guard let view = interaction.view else { return nil }
            return picture(ofRowAt: session.location(in: view), in: view)
        }

        func dragInteraction(
            _: UIDragInteraction,
            sessionIsRestrictedToDraggingApplication _: any UIDragSession,
        ) -> Bool {
            true
        }

        func dragInteraction(_: UIDragInteraction, sessionWillBegin _: any UIDragSession) {
            isDragging = true
            guard let held, let top = rail.top(held) else { return }
            // Held by the point pressed, wherever the row is by now. The finger has moved on since,
            // through the menu or out of it, and the session has reported each move, so the card
            // goes under it at once.
            rail.onPhase(held, .began, RailDrag.Finger(
                inRail: top + press.inRow,
                inScrollView: press.inScrollView,
            ))
            rail.onPhase(held, .changed, lastFinger)
        }

        func dragInteraction(
            _ interaction: UIDragInteraction,
            sessionDidMove session: any UIDragSession,
        ) {
            guard let held, let view = interaction.view else { return }
            lastFinger = finger(session.location(in: view), of: view)
            rail.onPhase(held, .changed, lastFinger)
        }

        /// The rail settles its own card, so nothing flies back.
        func dragInteraction(
            _: UIDragInteraction,
            previewForCancelling _: UIDragItem,
            withDefault _: UITargetedDragPreview,
        ) -> UITargetedDragPreview? {
            nil
        }

        /// The system doesn't say whether the finger let go or the drag was taken from it, so both
        /// drop the row; the app leaving the front puts it back first (`Rail.letGo(goingBack:)`).
        /// Rows that stopped moving meanwhile put it back too.
        func dragInteraction(
            _: UIDragInteraction,
            session _: any UIDragSession,
            willEndWith _: UIDropOperation,
        ) {
            isDragging = false
            guard let held else { return }
            self.held = nil
            rail.onPhase(held, rail.drags ? .ended : .cancelled, lastFinger)
        }
    }
}
#endif

extension Rail {
    /// Not at the accessibility text sizes: the menu is taller than its room there and scrolls, so
    /// a finger moving on from the hold scrolled it and could never drag the row.
    var offersMenu: Bool {
        menu != nil && !textSize.isAccessibilitySize
    }

    /// A hold on a row's content opens its menu, where there is one, and a drag from there moves
    /// it, where rows move.
    var holdMenu: some ViewModifier {
        RailMenuDragging(
            hasMenu: menu != nil,
            isEnabled: offersMenu && arriving == nil,
            drags: onMove != nil,
            row: { point in
                guard point.x > rowInset + columnWidth else { return nil }
                return data.lazy.compactMap { item in
                    heights.frames[item.id].map { (id: item.id, frame: $0) }
                }.first { $0.frame.contains(point) }
            },
            top: { heights.frames[$0]?.minY },
            items: { menu?($0) ?? [] },
            onPhase: dragged,
        )
    }
}

private struct RailMenuDragging<RowID: Hashable>: ViewModifier {
    /// Never changes for one rail, so the rows keep their identity.
    let hasMenu: Bool
    let isEnabled: Bool
    let drags: Bool
    let row: (CGPoint) -> (id: RowID, frame: CGRect)?
    let top: (RowID) -> CGFloat?
    let items: (RowID) -> [RailMenuItem]
    let onPhase: (RowID, RailDrag.Phase, RailDrag.Finger) -> Void
    @Environment(\.railEdges) private var edges
    @State private var isMenuOpen = false
    /// Kept out of the view's state, so a scroll doesn't redraw the rail.
    @State private var place = ScrollTop()

    func body(content: Content) -> some View {
        #if os(iOS)
        if hasMenu {
            content.background {
                RailMenuDrag(
                    isEnabled: isEnabled,
                    drags: drags,
                    scrollTop: { [place] in place.y },
                    row: row,
                    top: top,
                    items: items,
                    onMenu: { isMenuOpen = $0 },
                    onPhase: onPhase,
                )
            }
            .onGeometryChange(for: CGFloat.self) { [space = edges?.space] proxy in
                space.map {
                    proxy.frame(in: .global).minY - proxy.frame(in: .named($0)).minY
                } ?? 0
            } action: { [place] in place.y = $0 }
            .preference(key: RailHolding.self, value: isMenuOpen)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

private final class ScrollTop {
    var y: CGFloat = 0
}
