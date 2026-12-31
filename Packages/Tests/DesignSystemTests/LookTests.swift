import Foundation
import SwiftUI
import Testing
@testable import DesignSystem

/// The person's appearance is kept on the device and read as the app launches. A second `Look`
/// on the same defaults is a relaunch. A stored value that names no look opens as Dark rather than
/// failing, and any part stored opens as a choice made, never as a new install's Automatic.
@Suite("Look")
struct LookTests {
    private let suite = "LookTests-\(UUID().uuidString)"

    private func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try body(defaults)
    }

    /// The three parts of the choice, as one value to compare.
    /// Nonisolated, so a test's arguments can build it.
    nonisolated struct Choice: Equatable, Sendable, CustomStringConvertible {
        let appearance: Appearance
        let isAutomatic: Bool
        let isVoid: Bool

        init(_ appearance: Appearance, automatic: Bool = false, void: Bool = false) {
            (self.appearance, isAutomatic, isVoid) = (appearance, automatic, void)
        }

        @MainActor
        init(_ look: Look) {
            self.init(look.appearance, automatic: look.isAutomatic, void: look.isVoid)
        }

        var description: String {
            "\(appearance), automatic \(isAutomatic), Void \(isVoid)"
        }
    }

    @Test("A second Look on the same defaults opens with every choice the first set")
    func choiceSurvivesRelaunch() throws {
        try withDefaults { defaults in
            for appearance in Appearance.allCases {
                for automatic in [false, true] {
                    for void in [false, true] {
                        let look = Look(defaults: defaults)
                        look.appearance = appearance
                        look.isAutomatic = automatic
                        look.isVoid = void
                        let choice = Choice(appearance, automatic: automatic, void: void)
                        #expect(Choice(Look(defaults: defaults)) == choice)
                    }
                }
            }
        }
    }

    @Test("A new install follows the phone, and still does once Void is switched")
    func newInstallIsAutomatic() throws {
        try withDefaults { defaults in
            let look = Look(defaults: defaults)
            #expect(look.isAutomatic)
            #expect(look.colorScheme == nil)
            look.isVoid = true
            #expect(Choice(Look(defaults: defaults)) == Choice(.dark, automatic: true, void: true))
        }
    }

    @Test("One part stored alone is a choice made, not a new install", arguments: [
        (Look.appearanceKey, "light" as any Sendable, Choice(.light)),
        (Look.appearanceKey, "dark", Choice(.dark)),
        (Look.appearanceKey, "dusk", Choice(.dark)),
        (Look.automaticKey, false, Choice(.dark)),
        (Look.automaticKey, true, Choice(.dark, automatic: true)),
        (Look.voidKey, false, Choice(.dark)),
        (Look.voidKey, true, Choice(.dark, void: true)),
    ])
    func onePartStored(key: String, value: any Sendable, expected: Choice) throws {
        try withDefaults { defaults in
            defaults.set(value, forKey: key)
            #expect(Choice(Look(defaults: defaults)) == expected)
            #expect(Choice(Look(defaults: defaults)) == expected)
        }
    }

    /// Settings' Appearance. Automatic leaves the look last held in place, stored with it, as the
    /// switch it was before did.
    @Test("Automatic leaves the window free, Light and Dark hold it, and each reopens as chosen")
    func choices() throws {
        try withDefaults { defaults in
            Look(defaults: defaults).isVoid = true
            let made: [(AppearanceChoice, Choice)] = [
                (.light, Choice(.light, void: true)),
                (.automatic, Choice(.light, automatic: true, void: true)),
                (.dark, Choice(.dark, void: true)),
                (.automatic, Choice(.dark, automatic: true, void: true)),
            ]
            for (choice, stored) in made {
                Look(defaults: defaults).choose(choice)
                let reopened = Look(defaults: defaults)
                #expect(reopened.choice == choice)
                #expect(Choice(reopened) == stored)
                let held = stored.isAutomatic ? nil : stored.appearance.colorScheme
                #expect(reopened.colorScheme == held)
            }
        }
    }

    /// The switch only changes a dark app, so it is offered only where the app can be dark; its
    /// value is kept while it is not, so it comes back as it was.
    @Test("Void is offered only where the app can be dark, and kept while it isn't")
    func voidOffered() throws {
        try withDefaults { defaults in
            let look = Look(defaults: defaults)
            look.choose(.dark)
            look.isVoid = true
            #expect(look.offersVoid)
            look.choose(.light)
            #expect(!look.offersVoid)
            #expect(look.isVoid)
            look.choose(.automatic)
            #expect(look.offersVoid)
        }
    }
}
