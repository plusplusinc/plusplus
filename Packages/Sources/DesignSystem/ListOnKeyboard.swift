#if os(iOS)
import SwiftUI
import UIKit

/// A list that reads down to its newest row, over a bar that sits on the keyboard, or at the foot
/// of the safe area with the keyboard down. Lay it over the whole screen (`ignoresSafeArea()`), its
/// rows inset
/// by `Spacing.md`: a touch nearer the leading edge is the swipe back's.
///
/// It opens at the list's end, and stays there as the keyboard comes and goes and as the bar
/// grows, until the person scrolls it off, by finger or VoiceOver. A row added fades in and
/// scrolls it back there, at once with Reduce Motion. A row taken out in an animation goes in it,
/// the list scrolling with it no
/// farther than its end; in none, the list fades. A list shorter than its room stays at the top.
/// The list, the bar, and the keyboard move as one, a drag that takes the keyboard down included.
///
/// Both are laid out in UIKit, by its keyboard guide. With SwiftUI's own keyboard avoidance
/// (`safeAreaInset`, or a stack), in a sheet that the keyboard lifts from medium to large, the bar
/// went to the large height's foot at once, behind the keyboard, and climbed out from under it;
/// at the large height it led the keyboard by some 20 pt; and a scroll to the list's end as the
/// room changed lost its animation, the rows jumping ahead of the bar.
///
/// A sheet it is in brings the bar up with it: animated with the keyboard as well, it rose behind
/// it. Going, the sheet takes both as they were: its place is off the screen at once, and laid out
/// for that, the list and the bar went from it before it moved.
///
/// Animate nothing in the bar that changes its height, nor a row added: a part is laid out in the
/// height it had before it is given its new one, and an animation shows that step. The list keeps
/// its rows at its top through one taken out (`FromTheTop`).
struct ListOnKeyboard<List: View, Bar: View>: UIViewControllerRepresentable {
    @ViewBuilder let list: List
    @ViewBuilder let bar: Bar

    func makeUIViewController(context: Context) -> ListOnKeyboardController {
        ListOnKeyboardController(
            list: part(FromTheTop { list }, in: context),
            bar: part(bar, in: context),
        )
    }

    func updateUIViewController(_ controller: ListOnKeyboardController, context: Context) {
        controller.reduceMotion = context.environment.accessibilityReduceMotion
        controller.show(
            list: part(FromTheTop { list }, in: context),
            bar: part(bar, in: context),
            animation: context.transaction.animation,
        )
    }

    /// With what a hosted view doesn't get from UIKit by itself: the app's own values, for the
    /// colors. All of the environment, copied in, brought whether accessibility is on too, and
    /// what `accessibilityShown(_:)` then took out stayed in the tree.
    private func part(_ view: some View, in context: Context) -> AnyView {
        AnyView(
            view
                .environment(\.isVoid, context.environment.isVoid)
                .environment(\.isOnSheet, context.environment.isOnSheet),
        )
    }
}

/// A list as tall as it is when asked, and at the top of whatever height it is given, where a
/// hosting view centers what doesn't fill it.
private struct FromTheTop: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(.init(width: proposal.width, height: nil)) ?? .zero
        guard let height = proposal.height, height.isFinite else { return size }
        return CGSize(width: size.width, height: height)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        subviews.first?.place(at: bounds.origin, proposal: .init(width: bounds.width, height: nil))
    }
}

/// Takes the touches in its leading margin itself, so a swipe back from the screen's edge starts
/// there over a row too: a row's own swipe took it, and went nowhere.
private final class ScrollWithOpenEdge: UIScrollView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit != nil && point.x < Spacing.md ? self : hit
    }
}

final class ListOnKeyboardController: UIViewController, UIScrollViewDelegate {
    var reduceMotion = false

    private let list: UIHostingController<AnyView>
    private let bar: UIHostingController<AnyView>
    private let scroll = ScrollWithOpenEdge()
    private lazy var barHeight = bar.view.heightAnchor.constraint(equalToConstant: 0)
    private lazy var barOnKeyboard = bar.view.bottomAnchor
        .constraint(equalTo: view.keyboardLayoutGuide.topAnchor)
    /// Holds the bar where it is while the screen goes.
    private lazy var barHeld = bar.view.bottomAnchor.constraint(equalTo: view.topAnchor)
    /// From the moment the screen starts to come until it is there.
    private var isArriving = false
    /// The width the list and the bar were last measured at; nil once either has changed since.
    private var measuredWidth: CGFloat?
    /// Whether the text size has changed since they were measured.
    private var textSizeChanged = false
    /// The animation the list last changed in.
    private var listAnimation: Animation?
    /// Whether the list stays at its end: until the person scrolls it off, and again once they
    /// bring it back.
    private var isAtEnd = true
    /// While the list is laid out, whose scrolls are not the person's.
    private var isLayingOut = false

    init(list: AnyView, bar: AnyView) {
        self.list = UIHostingController(rootView: list)
        self.bar = UIHostingController(rootView: bar)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("Made in code")
    }

    /// `animation` is for the list alone, on its way out of a row.
    func show(list: AnyView, bar: AnyView, animation: Animation?) {
        withAnimation(animation) {
            self.list.rootView = list
        }
        self.bar.rootView = bar
        listAnimation = animation
        measuredWidth = nil
        viewIfLoaded?.setNeedsLayout()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        let textSize = [UITraitPreferredContentSizeCategory.self]
        registerForTraitChanges(textSize) { (self: Self, _) in
            self.measuredWidth = nil
            self.textSizeChanged = true
            self.view.setNeedsLayout()
        }
        scroll.delegate = self
        scroll.alwaysBounceVertical = true
        scroll.keyboardDismissMode = .interactive
        // Its room is set here, the bar's with it.
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.topEdgeEffect.isHidden = true
        scroll.bottomEdgeEffect.isHidden = true
        view.addSubview(scroll)
        add(list, to: scroll)
        add(bar, to: view)
        guard let bar = bar.view else { return }
        bar.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            barOnKeyboard,
            barHeight,
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        isArriving = true
        barHeld.isActive = false
        barOnKeyboard.isActive = true
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        isArriving = false
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        barHeld.constant = bar.view.frame.maxY
        barOnKeyboard.isActive = false
        barHeld.isActive = true
    }

    private func add(_ part: UIHostingController<AnyView>, to parent: UIView) {
        addChild(part)
        // Placed here: SwiftUI's own avoidance would lift what is in it again.
        part.safeAreaRegions = []
        part.view.backgroundColor = .clear
        parent.addSubview(part.view)
        part.didMove(toParent: self)
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        if measuredWidth != view.bounds.width {
            if textSizeChanged {
                // A field that grows with its words measures by the text it last laid out: not
                // laid out at the new size first, it stayed as tall as at a larger one.
                bar.view.layoutIfNeeded()
            }
            barHeight.constant = height(of: bar)
        }
    }

    /// Runs in the keyboard's own animation as that moves the bar, so the list moves in it too.
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        isLayingOut = true
        defer { isLayingOut = false }
        if isArriving {
            bar.view.layer.removeAllAnimations()
        }
        let change = layOutList()
        let grew = change == .grew
        scroll.frame = view.bounds
        let room = UIEdgeInsets(
            top: view.safeAreaInsets.top,
            left: 0,
            bottom: view.bounds.height - bar.view.frame.minY,
            right: 0,
        )
        if scroll.contentInset != room {
            scroll.contentInset = room
            scroll.scrollIndicatorInsets = room
        }
        if grew {
            isAtEnd = true
        }
        if grew || (change == .shrank && listAnimation == nil) {
            fade()
        }
        let end = endY
        let y = isAtEnd ? end : min(scroll.contentOffset.y, end)
        guard grew || !isUnderFinger, scroll.contentOffset.y != y else { return }
        let animation = switch change {
        // Not `.scroll`, whose bounce would take the newest row past the bar.
        case .grew: reduceMotion ? nil : Animation.spring(duration: Motion.scroll)
        case .shrank: listAnimation
        case nil: Animation?.none
        }
        if let animation {
            UIView.animate(animation) {
                scroll.contentOffset.y = y
            }
        } else {
            scroll.contentOffset.y = y
        }
    }

    private enum Change {
        case grew
        case shrank
    }

    /// Whether it grew or shrank, by a row added or taken out; nil as it opens, and at a new
    /// width or text size.
    private func layOutList() -> Change? {
        let width = view.bounds.width
        guard measuredWidth != width else { return nil }
        measuredWidth = width
        defer { textSizeChanged = false }
        let size = CGSize(width: width, height: height(of: list))
        let before = scroll.contentSize
        list.view.frame = CGRect(origin: .zero, size: size)
        scroll.contentSize = size
        guard before.width == width, before.height != size.height, !textSizeChanged
        else { return nil }
        return size.height > before.height ? .grew : .shrank
    }

    /// Fades to the list as it is now; what it held already stays as it is.
    private func fade() {
        let fade = CATransition()
        fade.type = .fade
        fade.duration = Motion.fade
        list.view.layer.add(fade, forKey: "fade")
    }

    private func height(of part: UIHostingController<AnyView>) -> CGFloat {
        part.sizeThatFits(in: CGSize(width: view.bounds.width, height: .infinity)).height
    }

    /// The scroll at the list's end; its top, where the list is shorter than its room.
    private var endY: CGFloat {
        let end = scroll.contentSize.height + scroll.contentInset.bottom - scroll.bounds.height
        return max(end, -scroll.contentInset.top)
    }

    private var isUnderFinger: Bool {
        scroll.isTracking || scroll.isDecelerating
    }

    func scrollViewDidScroll(_ scroll: UIScrollView) {
        // Any other, as VoiceOver's has no finger on it.
        if !isLayingOut {
            isAtEnd = scroll.contentOffset.y > endY - 1
        }
    }
}
#endif
