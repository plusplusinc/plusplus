import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// An exercise's words in its sheet, in a workout, a plan, and Log: its cues (`CuesCard`), stored
/// as its note, over its comments (`CommentsCard`). A tap on either pushes its page in the sheet
/// (`CuesPage`, `CommentsPage`), the sheet at full height while one is up (`SheetFill`).
///
/// The cues are kept as they are typed: the card has them as Back or a swipe shows it again, and
/// they are stored, trimmed, as the page goes, the whole sheet closed from it included, and as the
/// app is left.
struct ExerciseWords: View {
    enum Page {
        case cues
        case comments
    }

    private let exercise: Exercise
    private let session: AppSession
    /// The finished workout it is looked back at in, which a comment written here is then of.
    private let finished: WorkoutSession.ID?
    /// Runs with the tap that opens a page.
    private let onOpen: () -> Void

    @State private var page: Page?
    /// The cues as typed here, shown until the sheet goes, so the stored ones never flash back
    /// while a save lands; nil until their page first opens.
    @State private var draft: CuesDraft?
    /// The cues as last stored from here.
    @State private var saved: String?
    @State private var rise = SheetRise()
    @Environment(\.fillSheet) private var fillSheet
    @Environment(\.weightUnit) private var weightUnit

    /// `page` is the one it opens on, in a sheet then at full height already.
    init(
        of exercise: Exercise,
        session: AppSession,
        finished: WorkoutSession.ID? = nil,
        page: Page? = nil,
        onOpen: @escaping () -> Void = { },
    ) {
        self.exercise = exercise
        self.session = session
        self.finished = finished
        self.onOpen = onOpen
        _page = State(initialValue: page)
        _draft = State(initialValue: page == .cues ? CuesDraft(exercise.note) : nil)
    }

    var body: some View {
        // As far apart as the sheet's other cards.
        VStack(spacing: Spacing.sm) {
            WrittenCues(draft: draft, stored: exercise.note) { open(.cues) }
            let comments = session.comments[exercise.id]
            WrittenComments(comments: comments?.suffix(1)) { newest in
                CommentsCard(count: comments?.count, newest: newest?.last) { open(.comments) }
            }
        }
        .rises(by: rise)
        .navigationDestination(item: Binding { page } set: { if $0 == nil { close() } }) { page in
            switch page {
            case .cues:
                if let draft {
                    CuesPage(draft)
                        .onDisappear { save() }
                        .onReceive(
                            NotificationCenter.default
                                .publisher(for: UIApplication.willResignActiveNotification),
                        ) { _ in saveForLeaving() }
                }
            case .comments:
                ExerciseComments(id: exercise.id, session: session, finished: finished)
            }
        }
    }

    private func open(_ page: Page) {
        onOpen()
        // Both before the push (`SheetRise`).
        rise()
        fillSheet(true)
        if page == .cues, draft == nil {
            draft = CuesDraft(exercise.note)
        }
        self.page = page
    }

    private func close() {
        page = nil
        fillSheet(false)
    }

    /// As the app is left, which iOS may end before it comes back: iOS is asked to hold off
    /// suspending it until the save has landed, as `ExerciseForm` does for a name.
    private func saveForLeaving() {
        guard let saving = save() else { return }
        BackgroundLanding.land("Save cues") { await saving.value }
    }

    /// The save under way; nil with nothing changed.
    @discardableResult
    private func save() -> Task<Void, Never>? {
        guard let words = draft?.words.trimmedNote,
              words != saved ?? exercise.note else { return nil }
        saved = words
        return Task { [session, id = exercise.id, weightUnit] in
            await session.setNote(words, of: id, weightUnit: weightUnit)
        }
    }
}

/// The cues' card, which redraws as they are typed so that the sheet doesn't.
private struct WrittenCues: View {
    let draft: CuesDraft?
    let stored: String
    let onTap: () -> Void

    var body: some View {
        CuesCard(text: (draft?.words ?? stored).trimmedNote, onTap: onTap)
    }
}

/// An exercise's comments, wired to the session, which it reads itself, so a comment redraws
/// neither the exercise's sheet nor what is behind it.
private struct ExerciseComments: View {
    let id: Exercise.ID
    let session: AppSession
    let finished: WorkoutSession.ID?

    var body: some View {
        WrittenComments(comments: session.comments[id]?[...]) { comments in
            CommentsPage(comments, draft: draft) {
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
    let comments: ArraySlice<ExerciseComment>?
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

/// Takes the sheet a page is pushed in to full height, and, the page gone, back to the height it
/// had.
struct SheetFill: Equatable {
    let fill: (Bool) -> Void

    func callAsFunction(_ isFull: Bool) {
        fill(isFull)
    }

    /// Always equal, as `SheetExpansion` is and for its reasons.
    static func == (_: Self, _: Self) -> Bool {
        true
    }
}

extension EnvironmentValues {
    @Entry var fillSheet = SheetFill { _ in }
}
