import SwiftUI

/// The person's choice of how the app looks, kept on the device in `UserDefaults` and read as
/// the app launches, so the first frame already shows it: the look chosen (`appearance`, light
/// or dark), whether it follows the phone instead (`isAutomatic`), and whether dark is true
/// black (`isVoid`). A new install, with nothing stored, follows the phone; a change to any part
/// stores all three. A stored look that names none reads as `Appearance.initial`.
@Observable
public final class Look {
    public var appearance: Appearance {
        didSet { save() }
    }

    public var isAutomatic: Bool {
        didSet { save() }
    }

    /// Kept while its switch is hidden (Light held), so the switch comes back as it was.
    public var isVoid: Bool {
        didSet { save() }
    }

    @ObservationIgnored private let defaults: UserDefaults

    nonisolated static let appearanceKey = "appearance"
    nonisolated static let automaticKey = "appearance-automatic"
    nonisolated static let voidKey = "void"
    /// Every key the look is stored under, for a reset.
    public static let keys = [appearanceKey, automaticKey, voidKey]

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        appearance = defaults.string(forKey: Self.appearanceKey)
            .flatMap(Appearance.init(rawValue:)) ?? .initial
        // Any part stored is a choice made, so only a new install follows the phone unasked.
        let hasChoice = Self.keys.contains { defaults.object(forKey: $0) != nil }
        isAutomatic = hasChoice ? defaults.bool(forKey: Self.automaticKey) : true
        isVoid = defaults.bool(forKey: Self.voidKey)
    }

    private func save() {
        defaults.set(appearance.rawValue, forKey: Self.appearanceKey)
        defaults.set(isAutomatic, forKey: Self.automaticKey)
        defaults.set(isVoid, forKey: Self.voidKey)
    }

    /// What the window is held to: the look chosen, or nothing with Automatic on, so it follows
    /// the phone.
    public var colorScheme: ColorScheme? {
        isAutomatic ? nil : appearance.colorScheme
    }

    /// Whether the Void switch can do anything: the app can be dark, Dark held or
    /// Automatic on.
    public var offersVoid: Bool {
        isAutomatic || appearance == .dark
    }

    /// What Appearance is set to in Settings.
    public var choice: AppearanceChoice {
        guard !isAutomatic else { return .automatic }
        return switch appearance {
        case .light: .light
        case .dark: .dark
        }
    }

    /// Light and Dark hold that look. Automatic follows the phone, and leaves the look last held
    /// as it was.
    public func choose(_ choice: AppearanceChoice) {
        switch choice {
        case .automatic: break
        case .light: appearance = .light
        case .dark: appearance = .dark
        }
        isAutomatic = choice == .automatic
    }
}

/// The three things Appearance is set to in Settings, over the two values `Look` stores: a look
/// held, or the phone's own followed.
public nonisolated enum AppearanceChoice: CaseIterable, Sendable {
    case automatic
    case light
    case dark

    public var name: String {
        switch self {
        case .automatic: String(localized: "Automatic")
        case .light: String(localized: "Light")
        case .dark: String(localized: "Dark")
        }
    }
}
