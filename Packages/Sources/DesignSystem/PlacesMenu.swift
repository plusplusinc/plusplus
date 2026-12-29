#if os(iOS)
import SwiftUI

/// The rows of a workout's menu that go somewhere, the same on the workout screen (`NextMenu`)
/// and on a finished workout's page (`FinishedDay`): Routine, then the workout's `LogsMenu`.
struct PlacesMenu: View {
    let openRoutine: () -> Void
    let logs: [LogsMenu.Log]
    let openLog: (LogsMenu.Log.ID) -> Void

    var body: some View {
        PlaceButton("Routine", symbol: .routine, action: openRoutine)
        LogsMenu(logs, open: openLog)
    }
}

/// The SF Symbol each place goes by, the same in the drawer and in a workout's menus.
public enum PlaceSymbol: String {
    case workout = "checklist"
    case routine = "calendar"
    case log = "book.closed"
}

/// A menu's row that goes to `place`: its symbol, its name alone, no verb, and after it an arrow
/// that says it goes there (Dave, 2026-12-29). Not the chevron, which the system gives a row
/// opening a submenu.
struct PlaceButton: View {
    /// Typed, not an SF Symbol: a system menu puts a row's image before its words, whatever the
    /// label or its style says, and drops one set in them.
    private static let arrow = "\u{2192}"

    private let place: LocalizedStringResource
    private let symbol: PlaceSymbol
    private let line: String?
    private let action: () -> Void

    init(
        _ place: LocalizedStringResource,
        symbol: PlaceSymbol,
        line: String? = nil,
        action: @escaping () -> Void,
    ) {
        self.place = place
        self.symbol = symbol
        self.line = line
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(verbatim: "\(String(localized: place)) \(Self.arrow)")
            line.map { Text($0) }
            Image(systemName: symbol.rawValue)
        }
        .accessibilityLabel(
            [String(localized: place), line].compactMap(\.self)
                .joined(separator: ", "),
        )
    }
}
#endif
