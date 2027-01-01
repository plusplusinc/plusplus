#if os(iOS)
import SwiftUI

/// An exercise's comments, pushed in its sheet, as its cues are (`CuesPage`), titled "Comments":
/// the oldest at the top and the newest at the bottom, where it opens, over the field that adds
/// one (`CommentField`), which sits on the keyboard, and at the sheet's foot with the keyboard
/// down (`ListOnKeyboard`). Each is saved as it is sent.
///
/// The keyboard comes up by itself only as it opens with no comments yet, and stays up after a
/// send, whose comment fades in under the others, scrolled to. With Reduce Motion the list jumps
/// there. One deleted (`CommentList`) goes as the ones under it close over its room; with Reduce
/// Motion the list as it was fades into the list without it.
public struct CommentsPage: View {
    /// nil until they are read, for the moment that can take.
    private let comments: [WrittenComment]?
    @Binding private var draft: String
    private let onSend: () -> Void
    private let onDelete: (WrittenComment.ID) -> Void

    /// Whether it has shown any, so deleting the last doesn't bring the keyboard up.
    @State private var hasShownSome = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        _ comments: [WrittenComment]?,
        draft: Binding<String>,
        onSend: @escaping () -> Void,
        onDelete: @escaping (WrittenComment.ID) -> Void,
    ) {
        self.comments = comments
        _draft = draft
        self.onSend = onSend
        self.onDelete = onDelete
    }

    public var body: some View {
        ListOnKeyboard {
            CommentList(comments: comments ?? []) { id in
                withAnimation(reduceMotion ? nil : .snappy) { onDelete(id) }
            }
        } bar: {
            CommentField(
                text: $draft,
                opensWriting: comments?.isEmpty == true && !hasShownSome,
                onSend: onSend,
            )
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.sm)
            .background(alignment: .top) { fieldGround }
        }
        .onChange(of: comments?.isEmpty == false, initial: true) { _, isSome in
            if isSome {
                hasShownSome = true
            }
        }
        .ignoresSafeArea()
        .overlay(alignment: .top) { fade(from: .top) }
        .headerGround(fades: false)
        .background(Color.pp(.background))
        .navigationTitle(CommentsCard.label)
        .navigationBarTitleDisplayMode(.inline)
    }

    /// The screen's ground around the field and on down behind the keyboard, the comments fading
    /// out into it just over the field, as they do under the header.
    private var fieldGround: some View {
        VStack(spacing: 0) {
            fade(from: .bottom)
            Color.pp(.background)
                .frame(height: Self.groundDepth)
        }
        .offset(y: -Spacing.md)
    }

    /// As deep as the room the comments keep at either end, so at rest there it covers nothing.
    private func fade(from edge: UnitPoint) -> some View {
        LinearGradient(
            colors: [.pp(.background), .pp(.background).opacity(0)],
            startPoint: edge,
            endPoint: edge == .top ? .bottom : .top,
        )
        .frame(height: Spacing.md)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Past the foot of any screen, from anywhere the field can be.
    private static let groundDepth: CGFloat = 2000
}

/// Comments under each other, in the order given, across the screen. One swiped left shows the
/// system's red Delete, which a swipe all the way across does too, and one held, the system's
/// menu with Delete; neither asks anything first. Held, it lifts on a rounded platter in the
/// screen's own color, as a listed workout does.
struct CommentList: View {
    let comments: [WrittenComment]
    let onDelete: (WrittenComment.ID) -> Void

    /// The system draws a swiped action this far in from its row's end, so the row ends as far
    /// short of the screen's edge, and Delete in line with the field.
    private static let swipeInset = Spacing.sm
    private static let platter = RoundedRectangle(cornerRadius: Radius.key, style: .continuous)

    var body: some View {
        VStack(spacing: 0) {
            ForEach(comments) { comment in
                CommentWords(comment: comment)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, Spacing.sm)
                    .padding(.leading, Spacing.md)
                    .padding(.trailing, Spacing.md - Self.swipeInset)
                    .background(Color.pp(.background), in: Self.platter)
                    .contentShape(.rect)
                    .contentShape(.contextMenuPreview, Self.platter)
                    .contextMenu {
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            onDelete(comment.id)
                        }
                        .tint(nil)
                    }
                    .rowSwipe("Delete", value: comment.id, action: onDelete)
                    // As a row deleted from Log goes, so the ones under it never show through it.
                    .transition(.asymmetric(insertion: .identity, removal: AnyTransition(.cutAway)))
            }
        }
        .padding(.trailing, Self.swipeInset)
        .padding(.vertical, Spacing.sm)
        .swipeActionsContainer()
    }
}

/// Where a comment is written: a rounded field across the screen, as tall as its words up to
/// five lines, which then scroll in it. Return starts a new line. The round arrow at its trailing
/// end, on its last line, sends them (`SendButton`).
struct CommentField: View {
    @Binding var text: String
    /// Brings the keyboard up as it turns true, or opens with it up.
    var opensWriting = false
    let onSend: () -> Void

    static let placeholder = "Add a comment"

    @FocusState private var isWriting: Bool
    @ScaledMetric(relativeTo: .body) private var height = Touch.minimum

    private var hasWords: Bool {
        text.contains { !$0.isWhitespace }
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            TextField(
                Self.placeholder,
                text: $text,
                prompt: Text(Self.placeholder).foregroundStyle(.pp(.textSecondary)),
                axis: .vertical,
            )
            .font(.ppNote)
            .foregroundStyle(.pp(.textPrimary))
            .tint(.pp(.textPrimary))
            .lineLimit(1 ... 5)
            .focused($isWriting)
            .accessibilityIdentifier("comments.field")
            .padding(.leading, Spacing.md)
            .padding(.vertical, Spacing.sm)
            .frame(minHeight: height)
            SendButton(hasWords: hasWords, action: onSend)
        }
        .background(Color.pp(.surface), in: .rect(cornerRadius: height / 2))
        // The fill around the words writes too.
        .contentShape(.rect(cornerRadius: height / 2))
        .onTapGesture { isWriting = true }
        .onChange(of: opensWriting, initial: true) { _, opens in
            if opens {
                isWriting = true
            }
        }
    }
}

/// The round arrow that sends a comment: always there, gray and disabled until there are words to
/// send; nothing but spaces is no words.
struct SendButton: View {
    let hasWords: Bool
    let action: () -> Void

    @ScaledMetric(relativeTo: .body) private var height = Touch.minimum
    @ScaledMetric(relativeTo: .body) private var circle: CGFloat = 30

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.up")
                .font(.ppButton)
                .foregroundStyle(.pp(hasWords ? .onPrimaryKey : .textSecondary))
                .frame(width: circle, height: circle)
                .background(Color.pp(hasWords ? .primaryKey : .pillOnSurface), in: .circle)
                // Off at once: fading as a field of several lines shrank to one, it hung below it.
                .animation(hasWords ? .quickChange : nil, value: hasWords)
                .frame(width: height, height: height)
                .contentShape(.rect)
        }
        .buttonStyle(Undimmed())
        .accessibilityLabel("Send")
        .accessibilityIdentifier("comments.send")
        .disabled(!hasWords)
    }

    /// Dims only while pressed: the system's plain style dims a disabled label too, and the gray
    /// one all but went.
    private struct Undimmed: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.opacity(configuration.isPressed ? 0.5 : 1)
        }
    }
}

#Preview("Some") {
    @Previewable @State var draft = ""
    NavigationStack {
        CommentsPage(
            [
                WrittenComment(id: UUID(), when: "Dec 17", words: "Felt easy at 25"),
                WrittenComment(
                    id: UUID(),
                    when: "Dec 24",
                    words: "Left shoulder pinched on the last set, so I dropped to 20 and it "
                        + "went away",
                ),
            ],
            draft: $draft,
            onSend: { },
            onDelete: { _ in },
        )
    }
}

#Preview("None") {
    @Previewable @State var draft = ""
    NavigationStack {
        CommentsPage([], draft: $draft, onSend: { }, onDelete: { _ in })
    }
}
#endif
