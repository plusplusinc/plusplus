import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// An exercise's Comments card in its sheet (`CommentsCard`), and the screen it pushes
/// (`CommentLog`), wired to the session. Both read the session's comments themselves, so a
/// comment redraws neither the sheet nor what is behind it.
struct ExerciseComments: View {
    let id: Exercise.ID
    let session: AppSession
    /// The finished workout it is looked back at in, which a comment written here is then of.
    var finished: WorkoutSession.ID?
    /// Told true with the tap that opens the comments, and false as they are left.
    let onShow: (Bool) -> Void

    @State private var isShown = false

    var body: some View {
        WrittenComments(comments: session.comments[id]) { comments in
            CommentsCard(comments) { show(true) }
        }
        .navigationDestination(isPresented: Binding { isShown } set: { show($0) }) {
            ExerciseCommentsScreen(id: id, session: session, finished: finished)
        }
    }

    private func show(_ shows: Bool) {
        guard shows != isShown else { return }
        isShown = shows
        onShow(shows)
    }
}

private struct ExerciseCommentsScreen: View {
    let id: Exercise.ID
    let session: AppSession
    let finished: WorkoutSession.ID?

    @Environment(\.fitPage) private var fitPage

    var body: some View {
        WrittenComments(comments: session.comments[id]) { comments in
            CommentLog(comments, draft: draft, onPushed: fitPage?.expand) {
                session.comment(draft.wrappedValue, on: id, in: finished)
            } onDelete: { comment in
                session.deleteComment(comment, on: id)
            }
        }
    }

    /// Kept by the session, so words left unsent are there when the comments are next opened.
    private var draft: Binding<String> {
        Binding { session.commentDrafts[id] ?? "" } set: { session.commentDrafts[id] = $0 }
    }
}

/// Comments as they are drawn, each with when it was written as that reads now: on the newest
/// one's own minutes, so its "Now" goes as its first minute ends.
private struct WrittenComments<Content: View>: View {
    let comments: [ExerciseComment]?
    @ViewBuilder let content: ([WrittenComment]?) -> Content

    @State private var openedAt = Date.now
    @Environment(\.locale) private var locale

    var body: some View {
        let newest = comments?.last
        TimelineView(.periodic(
            from: newest?.writtenAt ?? openedAt,
            by: ExerciseComment.nowLength,
        )) { context in
            content(comments?.map { comment in
                WrittenComment(
                    id: comment.id,
                    when: comment.whenText(
                        at: context.date,
                        isNewest: comment.id == newest?.id,
                        locale: locale,
                    ),
                    words: comment.text,
                )
            })
        }
    }
}
