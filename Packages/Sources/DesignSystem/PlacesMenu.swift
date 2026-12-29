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

/// A menu's row that goes to `place`: its symbol and its name alone, no verb and no arrow after
/// it (Dave, 2026-12-29), since the system marks only a row that opens a submenu.
struct PlaceButton: View {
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
            Text(place)
            line.map { Text($0) }
            Image(systemName: symbol.rawValue)
        }
    }
}
#endif
