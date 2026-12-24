#if DEBUG
import SwiftUI

/// What a build says about itself: the session it came from, how it differs from `main`, and
/// what to try. `scripts/device.sh` writes `BuildNote.json` into this folder only while it
/// builds, so a build it didn't make has none, and nothing shows.
struct BuildNote: Decodable {
    /// New for every build.
    let id: String
    let title: String
    let message: String
    /// The Claude Code session that made the build, when the script could tell.
    let session: URL?

    static let current: BuildNote? = Bundle.main
        .url(forResource: "BuildNote", withExtension: "json")
        .flatMap { try? Data(contentsOf: $0) }
        .flatMap { try? JSONDecoder().decode(BuildNote.self, from: $0) }

    /// The last build whose note was closed: each shows by itself once.
    private static let closedKey = "closedBuildNote"

    var isClosed: Bool {
        UserDefaults.standard.string(forKey: Self.closedKey) == id
    }

    func close() {
        UserDefaults.standard.set(id, forKey: Self.closedKey)
    }
}

extension View {
    /// The build's note as an alert, with a button to its session.
    func buildNoteAlert(isPresented: Binding<Bool>) -> some View {
        modifier(BuildNoteAlert(isPresented: isPresented))
    }

    /// Shows the note by itself on a build's first launch.
    func buildNoteAtLaunch() -> some View {
        modifier(BuildNoteAtLaunch())
    }
}

private struct BuildNoteAlert: ViewModifier {
    @Binding var isPresented: Bool
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content.alert(
            BuildNote.current?.title ?? "",
            isPresented: $isPresented,
            presenting: BuildNote.current,
        ) { note in
            if let session = note.session {
                Button("Open session") {
                    note.close()
                    openURL(session)
                }
            }
            Button("OK", role: .cancel) { note.close() }
        } message: { note in
            Text(note.message)
        }
    }
}

private struct BuildNoteAtLaunch: ViewModifier {
    @State private var isPresented = false

    func body(content: Content) -> some View {
        content
            .buildNoteAlert(isPresented: $isPresented)
            .onAppear {
                isPresented = BuildNote.current.map { !$0.isClosed } ?? false
            }
    }
}
#endif
