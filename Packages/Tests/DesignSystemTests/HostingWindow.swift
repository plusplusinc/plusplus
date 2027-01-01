// Runs only where UIKit exists, as the suites that use it do.
#if canImport(UIKit) && !os(watchOS)

import UIKit

extension UIWindow {
    /// A key window of a phone's size showing `host` at the text size `category`, for the
    /// suites that need a field to take focus, a size to change live, or every layout pass seen.
    ///
    /// The package's tests run with no host app, so there is no scene for
    /// `init(windowScene:)`; this is the one place that uses the deprecated `init(frame:)`, which
    /// still lays out, takes traits, and focuses a field.
    static func sceneless(
        hosting host: UIViewController,
        at category: UIContentSizeCategory,
    ) -> UIWindow {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
        window.traitOverrides.preferredContentSizeCategory = category
        window.rootViewController = host
        window.makeKeyAndVisible()
        return window
    }

    /// `host` as the system shows a sheet of it at `.medium`: half the screen, the Home
    /// indicator's room a bottom safe area. The system sheet itself shows only in the running
    /// app.
    static func sheet(
        hosting host: UIViewController,
        at category: UIContentSizeCategory,
    ) -> UIWindow {
        host.additionalSafeAreaInsets.bottom = 34
        let window = sceneless(hosting: host, at: category)
        // Off the screen's bottom edge too, whose own room would be in the safe area until then.
        window.frame.size.height /= 2
        return window
    }

    /// How much taller the first scroll view's content is than its room; nil with none.
    var scrollOverflow: CGFloat? {
        firstScrollView.map { scroll in
            scroll.contentSize.height + scroll.adjustedContentInset.top
                + scroll.adjustedContentInset.bottom - scroll.bounds.height
        }
    }

    /// The first scroll view in this window, as a hosted `ScrollView` makes one.
    var firstScrollView: UIScrollView? {
        func find(in view: UIView) -> UIScrollView? {
            if let scroll = view as? UIScrollView {
                return scroll
            }
            return view.subviews.lazy.compactMap { find(in: $0) }.first
        }
        return find(in: self)
    }

    /// Lets every update the last step started reach the layout.
    func settle() {
        for _ in 0 ..< 10 {
            layoutIfNeeded()
            RunLoop.main.run(mode: .default, before: .now)
        }
    }
}

extension UIView {
    /// Every view of `type` in this one, depth first.
    func views<Found: UIView>(of type: Found.Type) -> [Found] {
        [self as? Found].compactMap(\.self) + subviews.flatMap { $0.views(of: type) }
    }
}

#endif
