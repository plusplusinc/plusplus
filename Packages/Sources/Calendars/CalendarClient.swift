import Foundation

/// Whether iOS lets the app read and change calendars, as it answers now.
public enum CalendarAccess: Sendable {
    /// Never asked: iOS's prompt hasn't been shown.
    case notAsked
    case allowed
    /// No, or only to add events, which can't keep them up to date.
    case refused
}

/// A calendar's color, in sRGB from 0 to 1.
public struct CalendarColor: Equatable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// The app's green, as its accent is: what its calendar is made in.
    public static let made = Self(red: 0x46 / 255, green: 0xD1 / 255, blue: 0x7C / 255)
}

/// A calendar on the phone, the app's or another's.
public struct ListedCalendar: Equatable, Sendable {
    public let id: String
    public let title: String
    /// As Calendar shows it now: the person can change it there, as they can the title.
    public let color: CalendarColor
    /// Whether it can be changed and deleted, as a subscribed one can't.
    public let isEditable: Bool

    public init(id: String, title: String, color: CalendarColor, isEditable: Bool) {
        self.id = id
        self.title = title
        self.color = color
        self.isEditable = isEditable
    }
}

/// An account that may hold a new calendar. EventKit says whether it allows one only by trying.
public struct CalendarAccount: Equatable, Sendable {
    public enum Kind: Sendable {
        case iCloud
        case other
        /// The phone's own, which Calendar hides while iCloud's calendars are on.
        case local
    }

    public let id: String
    public let kind: Kind
    /// Whether it holds the calendar new events go to.
    public let isDefault: Bool

    public init(id: String, kind: Kind, isDefault: Bool) {
        self.id = id
        self.kind = kind
        self.isDefault = isDefault
    }

    /// The accounts in the order to try: iCloud, the default calendar's, the others, and the
    /// phone's own. The default can be a work account, where workouts shouldn't land.
    static func inOrder(_ accounts: [Self]) -> [Self] {
        func rank(_ account: Self) -> Int {
            if account.kind == .iCloud { return 0 }
            if account.isDefault { return 1 }
            return account.kind == .other ? 2 : 3
        }
        return accounts.enumerated()
            .sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }
            .map(\.element)
    }
}

/// The app's one way to the phone's calendars: closures, so everything above it is tested with a
/// fake that holds calendars of its own, and only `live` calls EventKit. What to write and where
/// is `WorkoutCalendarWriter`'s.
public struct CalendarClient: Sendable {
    public var access: @Sendable () -> CalendarAccess
    /// Brings up iOS's prompt for full access; returns at once if it was refused before.
    public var ask: @Sendable () async throws -> Void
    /// Every calendar that holds events.
    public var calendars: @Sendable () async -> [ListedCalendar]
    public var accounts: @Sendable () async -> [CalendarAccount]
    /// Makes a calendar with a title in an account, and returns its id.
    public var make: @Sendable (String, CalendarAccount.ID) async throws -> String
    /// The events in the calendar with an id, over a stretch of at most four years.
    public var events: @Sendable (String, DateInterval) async -> [PlacedEvent]
    /// Is handed the ids of the events being added, in order, before any is saved.
    public typealias Adding = @Sendable ([EventID]) async -> Void
    /// Makes the changes in the calendar with an id, and in no other, and returns the ids of the
    /// events added, as they are once saved.
    public var change: @Sendable (String, CalendarChanges, Adding) async throws -> [EventID]
    /// Deletes the calendar with an id, and every event in it.
    public var removeCalendar: @Sendable (String) async throws -> Void

    public init(
        access: @escaping @Sendable () -> CalendarAccess,
        ask: @escaping @Sendable () async throws -> Void,
        calendars: @escaping @Sendable () async -> [ListedCalendar],
        accounts: @escaping @Sendable () async -> [CalendarAccount],
        make: @escaping @Sendable (String, CalendarAccount.ID) async throws -> String,
        events: @escaping @Sendable (String, DateInterval) async -> [PlacedEvent],
        change: @escaping @Sendable (String, CalendarChanges, Adding) async throws -> [EventID],
        removeCalendar: @escaping @Sendable (String) async throws -> Void,
    ) {
        self.access = access
        self.ask = ask
        self.calendars = calendars
        self.accounts = accounts
        self.make = make
        self.events = events
        self.change = change
        self.removeCalendar = removeCalendar
    }

    /// No calendars: never asked, and nothing read or written.
    public static var unavailable: Self {
        Self(
            access: { .notAsked },
            ask: { },
            calendars: { [] },
            accounts: { [] },
            make: { _, _ in "" },
            events: { _, _ in [] },
            change: { _, _, _ in [] },
            removeCalendar: { _ in },
        )
    }
}

extension CalendarAccount: Identifiable { }
