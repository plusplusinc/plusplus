#if os(iOS)
import SwiftUI

/// The rows of a workout's menu that go somewhere, the same on the workout screen (`NextMenu`)
/// and on a finished workout's page (`FinishedDay`): Routine, then the workout's `LogsMenu`.
struct PlacesMenu: View {
    let openRoutine: () -> Void
    let logs: [LogsMenu.Log]
    let openLog: (LogsMenu.Log.ID) -> Void

    var body: some View {
        PlaceButton("Routine", action: openRoutine)
            .accessibilityIdentifier("menu.routine")
        LogsMenu(logs, open: openLog)
    }
}

/// A menu's row that goes to `place`: its name alone, no verb, and an arrow that says it goes
/// there. Not the chevron, which the system gives a row opening a submenu, nor the arrow up and
/// out, which leaves the app.
struct PlaceButton: View {
    private let place: LocalizedStringKey
    private let line: String?
    private let action: () -> Void

    init(_ place: LocalizedStringKey, line: String? = nil, action: @escaping () -> Void) {
        self.place = place
        self.line = line
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(place)
            line.map { Text($0) }
            Image(systemName: "arrow.forward")
        }
    }
}
#endif
