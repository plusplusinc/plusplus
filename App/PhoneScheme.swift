import SwiftUI
import UIKit

extension View {
    /// Keeps `scheme` on the phone's own light or dark, whatever the window is held to. With
    /// nothing held (Automatic on), it is the window scene's, which changes with the phone. With
    /// Light or Dark held, the environment's `colorScheme` and the scene's traits are the held one,
    /// dark under Dark even on a light phone, so it is the screen's, which the held appearance
    /// never reaches. The screen tells nothing of a change and can take it well after the scene
    /// has, so it is read only then. Read as the view comes on screen, as the scene's
    /// traits change, and each time the app becomes active, which a change from Control Center or
    /// the Settings app makes it do. `isHeld` is asked at each read, not kept.
    func phoneScheme(_ scheme: Binding<ColorScheme?>, isHeld: @escaping () -> Bool) -> some View {
        background { PhoneSchemeProbe(scheme: scheme, isHeld: isHeld) }
    }
}

private struct PhoneSchemeProbe: UIViewRepresentable {
    @Binding var scheme: ColorScheme?
    let isHeld: () -> Bool

    func makeUIView(context _: Context) -> ProbeView {
        let view = ProbeView()
        view.isUserInteractionEnabled = false
        view.onChange = { scheme = $0 }
        view.isHeld = isHeld
        return view
    }

    func updateUIView(_ view: ProbeView, context _: Context) {
        view.onChange = { scheme = $0 }
        view.isHeld = isHeld
    }

    final class ProbeView: UIView {
        var onChange: (ColorScheme) -> Void = { _ in }
        var isHeld: () -> Bool = { true }
        private var registration: any UITraitChangeRegistration?
        private weak var watched: UIWindowScene?
        private var reported: ColorScheme?

        override init(frame: CGRect) {
            super.init(frame: frame)
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(reread),
                name: UIApplication.didBecomeActiveNotification,
                object: nil,
            )
        }

        @available(*, unavailable)
        required init?(coder _: NSCoder) {
            fatalError("init(coder:) is not used")
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let registration {
                watched?.unregisterForTraitChanges(registration)
                self.registration = nil
            }
            guard let scene = window?.windowScene else { return }
            watched = scene
            reread()
            registration = scene.registerForTraitChanges(
                [UITraitUserInterfaceStyle.self],
            ) { [weak self] (_: UIWindowScene, _: UITraitCollection) in
                self?.reread()
            }
        }

        @objc private func reread() {
            guard let scene = window?.windowScene else { return }
            let traits = isHeld() ? scene.screen.traitCollection : scene.traitCollection
            let read: ColorScheme = traits.userInterfaceStyle == .light ? .light : .dark
            guard read != reported else { return }
            reported = read
            // After the update under way: a trait change can arrive during one, and state set
            // during a view update is dropped with a warning.
            DispatchQueue.main.async { [onChange] in onChange(read) }
        }
    }
}
