// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
import UIKit

/// The accessibility tree SwiftUI builds for a hosted view, as automation reads it. SwiftUI builds
/// it only once accessibility is on, which nothing public turns on in a test process, so this
/// turns it on as the system does for VoiceOver and automation, through libAccessibility, and
/// reads each node's `automationElements`, the children `axe describe-ui` and XCTest see.
@MainActor
enum AccessibilityTree {
    /// The nodes with no children under `root`.
    static func leaves(of root: some View) throws -> [NSObject] {
        try whileOn { reading(root) { leaves(under: $0) } }
    }

    /// Every node under `root`, each before its children.
    static func nodes(of root: some View) throws -> [NSObject] {
        try whileOn { reading(root) { nodes(under: $0) } }
    }

    /// Runs `body` with the tree on, as for a test that hosts its own view and changes it after
    /// its first layout, reading it with `leaves(under:)` between changes.
    static func whileOn<T>(_ body: () throws -> T) throws -> T {
        try setAccessibilityEnabled(true)
        defer { try? setAccessibilityEnabled(false) }
        return try body()
    }

    /// `whileOn(_:)` for a test that waits in real time between reads, so the view's own tasks,
    /// as a key's swap, run meanwhile: a nested run loop doesn't run them.
    static func whileOn<T>(_ body: () async throws -> T) async throws -> T {
        try setAccessibilityEnabled(true)
        defer { try? setAccessibilityEnabled(false) }
        return try await body()
    }

    /// What `read` finds under `root`, hosted in a window and laid out.
    private static func reading(
        _ root: some View,
        _ read: (UIView) -> [NSObject],
    ) -> [NSObject] {
        let host = UIHostingController(rootView: root)
        let window = UIWindow.sceneless(hosting: host, at: .large)
        defer { window.isHidden = true }
        window.settle()
        return read(host.view)
    }

    private static func nodes(under node: NSObject) -> [NSObject] {
        [node] + automationElements(of: node).flatMap { nodes(under: $0) }
    }

    static func leaves(under node: NSObject) -> [NSObject] {
        let children = automationElements(of: node)
        return children.isEmpty ? [node] : children.flatMap { leaves(under: $0) }
    }

    private static func automationElements(of node: NSObject) -> [NSObject] {
        let selector = NSSelectorFromString("automationElements")
        guard node.responds(to: selector) else { return [] }
        return node.perform(selector)?.takeUnretainedValue() as? [NSObject] ?? []
    }

    private static func setAccessibilityEnabled(_ enabled: Bool) throws {
        typealias SetEnabled = @convention(c) (Bool) -> Void
        let symbol = try #require(
            dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW)
                .flatMap { dlsym($0, "_AXSApplicationAccessibilitySetEnabled") },
            "libAccessibility has no switch to turn accessibility on",
        )
        unsafeBitCast(symbol, to: SetEnabled.self)(enabled)
    }
}

#endif
