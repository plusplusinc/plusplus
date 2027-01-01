#if os(iOS)
import SwiftUI
import UIKit

/// Takes the sheet a view is in to its full height ahead of what the same tap pushes in it.
///
/// SwiftUI pushes a screen before it hands UIKit a sheet's new detent, though both change
/// together, and UIKit keeps the pushed screen at the size it was pushed at until the push is
/// over: pushed from the half height, a list came in with the rows that fit there over an empty
/// lower half, and the rest showed all at once 0.6 s after the tap. Told here, UIKit has laid the sheet
/// out at its full height, rising to it, before the push begins. Set the detent too, in the same
/// tap, so SwiftUI has the height the sheet is at.
@MainActor
public final class SheetRise {
    fileprivate weak var controller: UIViewController?

    public init() { }

    public func callAsFunction() {
        guard let sheet = controller?.sheetPresentationController else { return }
        sheet.animateChanges {
            // A sheet as tall as its content has no full height until it is asked for one.
            if !sheet.detents.contains(where: { $0.identifier == .large }) {
                sheet.detents.append(.large())
            }
            sheet.selectedDetentIdentifier = .large
        }
    }
}

extension View {
    /// Gives `rise` the sheet this view is in.
    public func rises(by rise: SheetRise) -> some View {
        background(SheetFinder(rise: rise).accessibilityHidden(true))
    }
}

private struct SheetFinder: UIViewControllerRepresentable {
    let rise: SheetRise

    func makeUIViewController(context _: Context) -> UIViewController {
        let controller = UIViewController()
        rise.controller = controller
        return controller
    }

    func updateUIViewController(_ controller: UIViewController, context _: Context) {
        rise.controller = controller
    }
}
#endif
