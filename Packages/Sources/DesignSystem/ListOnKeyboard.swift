#if os(iOS)
import SwiftUI
import UIKit

/// A list that reads down to its newest row, over a bar that sits on the keyboard, or at the foot
/// of the safe area with the keyboard down. Lay it over the whole screen (`ignoresSafeArea()`).
///
/// It opens at the list's end, and stays there as the keyboard comes and goes and as the bar
/// grows, until a finger scrolls it off. A row added fades in and scrolls it back there, at once
/// with Reduce Motion. A row taken out in an animation goes in it, the list scrolling with it no
/// farther than its end; in none, the list fades. A list shorter than its room stays at the top.
/// The list, the bar, and the keyboard move as one, a drag that takes the keyboard down included.
///
/// Both are laid out in UIKit, by its keyboard guide. With SwiftUI's own keyboard avoidance
/// (`safeAreaInset`, or a stack), in a sheet that the keyboard lifts from medium to large, the bar
/// went to the large height's foot at once, behind the keyboard, and climbed out from under it;
/// at the large height it led the keyboard by some 20 pt; and a scroll to the list's end as the
/// room changed lost its animation, the rows jumping ahead of the bar.
///
/// Animate nothing in the bar that changes its height, nor a row added: a part is laid out in the
/// height it had before it is given its new one, and an animation shows that step. The list keeps
/// its rows at its top through one taken out (`FromTheTop`).
struct ListOnKeyboard<List: View, Bar: View>: UIViewControllerRepresentable {
    @ViewBuilder let list: List
    @ViewBuilder let bar: Bar
    /// Runs once it is on screen: pushed, as the push ends.
    var onAppeared: () -> Void = { }

    func makeUIViewController(context: Context) -> ListOnKeyboardController {
        ListOnKeyboardController(
            list: part(FromTheTop { list }, in: context),
            bar: part(bar, in: context),
        )
    }

    func updateUIViewController(_ controller: ListOnKeyboardController, context: Context) {
        controller.onAppeared = onAppeared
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

final class ListOnKeyboardController: UIViewController, UIScrollViewDelegate {
    var onAppeared: () -> Void = { }
    var reduceMotion = false

    private let list: UIHostingController<AnyView>
    private let bar: UIHostingController<AnyView>
    private let scroll = UIScrollView()
    private lazy var barHeight = bar.view.heightAnchor.constraint(equalToConstant: 0)
    private lazy var barBottom = bar.view.bottomAnchor
        .constraint(equalTo: view.keyboardLayoutGuide.topAnchor)
    /// Where the keyboard last said it was going, on the screen.
    private var keyboard: (frame: CGRect, screen: UIScreen)?
    /// The width the list and the bar were last measured at; nil once either has changed since.
    private var measuredWidth: CGFloat?
    /// Whether the text size has changed since they were measured.
    private var textSizeChanged = false
    /// The animation the list last changed in.
    private var listAnimation: Animation?
    /// Whether the list stays at its end: until a finger scrolls it off, and again once one
    /// brings it back.
    private var isAtEnd = true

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
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(keyboardWillMove),
            name: UIResponder.keyboardWillChangeFrameNotification,
            object: nil,
        )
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
            barBottom,
            barHeight,
        ])
    }

    /// How far under the view's own keyboard guide the keyboard is. That guide never goes below
    /// the view's safe area, and a screen pushed as the keyboard lifts its sheet from medium to
    /// large keeps the medium height until the push ends: the bar rode 48 pt over the keyboard,
    /// then dropped onto it in one frame.
    private var keyboardDrop: CGFloat {
        guard let (frame, screen) = keyboard, frame.minY < screen.bounds.height else { return 0 }
        let top = view.convert(frame, from: screen.coordinateSpace).minY
        return max(0, top - view.keyboardLayoutGuide.layoutFrame.minY)
    }

    @objc private func keyboardWillMove(_ note: Notification) {
        guard let screen = note.object as? UIScreen,
              let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
        else { return }
        keyboard = (frame, screen)
    }

    private func add(_ part: UIHostingController<AnyView>, to parent: UIView) {
        addChild(part)
        // Placed here: SwiftUI's own avoidance would lift what is in it again.
        part.safeAreaRegions = []
        part.view.backgroundColor = .clear
        parent.addSubview(part.view)
        part.didMove(toParent: self)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        onAppeared()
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
        let drop = keyboardDrop
        if barBottom.constant != drop {
            barBottom.constant = drop
            view.layoutIfNeeded()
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
        if isUnderFinger {
            isAtEnd = scroll.contentOffset.y > endY - 1
        }
    }
}
#endif
