import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// An exercise's Comments card in its sheet (`CommentsCard`), and the screen it pushes
/// (`CommentLog`), wired to the session. Both read the session's comments themselves, so a
/// comment redraws neither the sheet nor the workout behind it.
struct ExerciseComments: View {
    let id: Exercise.ID
    let session: AppSession
    /// Runs with the tap that opens the comments.
    let onOpen: () -> Void

    @State private var isShown = false

    var body: some View {
        WrittenComments(comments: session.comments[id]) { comments in
            CommentsCard(comments) {
                onOpen()
                isShown = true
            }
        }
        .navigationDestination(isPresented: $isShown) {
            ExerciseCommentsScreen(id: id, session: session)
        }
    }
}

private struct ExerciseCommentsScreen: View {
    let id: Exercise.ID
    let session: AppSession

    var body: some View {
        WrittenComments(comments: session.comments[id]) { comments in
            CommentLog(comments, draft: draft) {
                session.comment(draft.wrappedValue, on: id)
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
        TimelineView(.periodic(
            from: comments?.last?.writtenAt ?? openedAt,
            by: ExerciseComment.nowLength,
        )) { context in
            content(comments?.map { comment in
                WrittenComment(
                    id: comment.id,
                    when: comment.whenText(at: context.date, locale: locale),
                    words: comment.text,
                )
            })
        }
    }
}
