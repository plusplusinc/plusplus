#if os(iOS)
import SwiftUI

/// "Logs" in the menu under a workout's name, on the workout screen (`NextMenu`) and a finished
/// workout's page (`FinishedDay`): a submenu of the times the workout was done, the newest first,
/// each opening its page. A workout with none leaves it out.
public struct LogsMenu: View {
    /// A time through the workout: its day, "Mon, Dec 28", and under it its length, "42 min".
    public struct Log: Identifiable {
        public let id: UUID
        let day: String
        let length: String

        public init(id: UUID, day: String, length: String) {
            self.id = id
            self.day = day
            self.length = length
        }
    }

    private let logs: [Log]
    private let open: (Log.ID) -> Void

    public init(_ logs: [Log], open: @escaping (Log.ID) -> Void) {
        self.logs = logs
        self.open = open
    }

    public var body: some View {
        if !logs.isEmpty {
            // No picture: the rows beside it have none (`PlaceButton`), and one set its words in.
            Menu("Logs") {
                ForEach(logs) { log in
                    Button { open(log.id) } label: {
                        Text(log.day)
                        Text(log.length)
                    }
                }
            }
            .accessibilityIdentifier("logs")
        }
    }
}

#Preview {
    Menu("Open") {
        LogsMenu([
            .init(id: UUID(), day: "Mon, Dec 28", length: "42 min"),
            .init(id: UUID(), day: "Mon, Dec 21", length: "45 min"),
        ]) { _ in }
    }
}
#endif
