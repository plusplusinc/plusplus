#if os(iOS)
import SwiftUI

/// The top of a section's card on a rail: its name, in the exercises' column, gray so it stays
/// behind them, and at the card's trailing edge its menu, with Rename and Remove section.
///
/// The name is a field where it is: a tap on it, or Rename, puts the caret in it, and Return ends
/// the typing (`SectionNameChips` over the keyboard fill it with a tap). It wraps, and the card
/// grows with it. Unnamed, a dimmer "Section name" stands in. In a workout, when it isn't
/// `isEditable`, there is no menu, and an unnamed one shows nothing: only what a card keeps over
/// its first line, which a row's own inset makes as much over an exercise as it is over a name.
///
/// VoiceOver reads it as a heading, "Section, unnamed" without a name, which a double tap edits;
/// while it is being typed in, as the field it is.
public struct SectionHead: View {
    private let id: UUID
    private let name: String
    private let isEditable: Bool
    private let focus: FocusState<UUID?>.Binding?
    private let touches: TouchRegions
    private let rename: (String) -> Void
    private let remove: () -> Void

    /// `focus` holds the id of the section whose name is being typed; nil leaves the name
    /// unfocused, as a snapshot draws it. `touches` are those the field counts itself among, so a
    /// touch on it doesn't end the typing. `rename` is called on every change to the name,
    /// with the spaces typed at its ends.
    public init(
        _ id: UUID,
        name: String,
        isEditable: Bool,
        focus: FocusState<UUID?>.Binding? = nil,
        touches: TouchRegions = TouchRegions(),
        rename: @escaping (String) -> Void = { _ in },
        remove: @escaping () -> Void = { },
    ) {
        self.id = id
        self.name = name
        self.isEditable = isEditable
        self.focus = focus
        self.touches = touches
        self.rename = rename
        self.remove = remove
    }

    @Environment(\.isRailTurning) private var isTurning
    @Environment(\.dynamicTypeSize) private var textSize
    /// The name as it is being typed: `name` can lack a space just typed at its end, which is the
    /// start of the next word, and, between two keys before the next drawing, the first's letter.
    @State private var draft: String?

    private static let placeholder = "Section name"

    private var isShown: Bool {
        !name.isEmpty || isEditable
    }

    private var isEditing: Bool {
        focus?.wrappedValue == id
    }

    /// The name is always there, seen or not: put in as End's list moves, it was drawn where it
    /// would end, with the exercise still passing over it. And always the field, in a workout too:
    /// text in its place could wrap elsewhere, and the name would rewrap as it was tapped.
    public var body: some View {
        RailColumns {
            RailNodeColumn()
            HStack(alignment: .top, spacing: Spacing.sm) {
                field
                    // An empty field's baseline is at its top, which would put the column above
                    // it, and the card shorter by that at the first letter: the menu's counts.
                    .alignmentGuide(.firstTextBaseline) { $0.height }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // The exercise under it moves up into its place, and back.
                    .animation(pace(isShown)) { $0.opacity(isShown ? 1 : 0) }
                menu
                    .animation(pace(isEditable)) { $0.opacity(isEditable ? 1 : 0) }
                    .allowsHitTesting(isEditable)
                    .accessibilityShown(isEditable)
            }
        }
        .padding(.top, Spacing.md)
        .padding(.bottom, Spacing.sm + Spacing.xs)
        .frame(height: isShown ? nil : Spacing.sm, alignment: .top)
        .background { heading }
        // On its own, so the heading comes before its own menu, not before every row.
        .accessibilityElement(children: .contain)
    }

    /// As a finished workout turns into the workout, the exercise under it clears the name's place
    /// only over half way.
    private func pace(_ isComing: Bool) -> Animation {
        guard isComing else { return .fadeOut }
        return isTurning ? FinishedMotion.nameArrival : .fadeAfterOut
    }

    private var field: some View {
        let typed = Binding {
            draft ?? name
        } set: { typed in
            let current = draft ?? name
            guard typed != current else { return }
            if Self.isReturn(typed, in: current) {
                focus?.wrappedValue = nil
            } else {
                // Pasted, a line's end is a space.
                let text = String(typed.map { $0.isNewline ? " " : $0 })
                draft = text
                rename(text)
            }
        }
        return TextField(
            Self.placeholder,
            text: typed,
            prompt: Text(Self.placeholder).foregroundStyle(.pp(.textTertiary)),
            axis: .vertical,
        )
        .font(.ppRowTitle)
        .foregroundStyle(.pp(.textSecondary))
        .tint(.pp(.textPrimary))
        .submitLabel(.done)
        .modifier(Focused(binding: focus, id: id))
        // Made smaller, its text left the field as tall as it was, and a gap under the name.
        .id(textSize)
        .onChange(of: isEditing) { draft = nil }
        .touchRegion(touches)
        .allowsHitTesting(isEditable)
        .accessibilityLabel(Self.placeholder)
        .accessibilityIdentifier("section.name")
        .accessibilityShown(isEditing)
    }

    /// Whether `typed` is `name` with Return pressed in it: one line's end at the caret, or in
    /// place of the words selected, which the name keeps.
    static func isReturn(_ typed: String, in name: String) -> Bool {
        let parts = typed.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        guard parts.count == 2 else { return false }
        return parts[0].count + parts[1].count <= name.count
            && name.hasPrefix(parts[0]) && name.hasSuffix(parts[1])
    }

    /// What VoiceOver reads while the name isn't being typed.
    private var heading: some View {
        Color.clear
            .accessibilityElement()
            .accessibilityLabel(name.isEmpty ? "Section, unnamed" : name)
            .accessibilityAddTraits(isEditable ? [.isHeader, .isButton] : [
                .isHeader,
                .isStaticText,
            ])
            .accessibilityHint(isEditable ? "Renames the section." : "")
            .accessibilityAction {
                if isEditable {
                    focus?.wrappedValue = id
                }
            }
            // Before the menu, which it is drawn behind.
            .accessibilitySortPriority(1)
            .accessibilityIdentifier("section.heading")
            .accessibilityShown(isShown && !isEditing)
    }

    /// Beside the name's first line, whatever lines follow, reaching past the room it keeps there
    /// so a thumb finds it. The room stays in a workout, or a name would rewrap at Start.
    private var menu: some View {
        Self.dots
            .hidden()
            .overlay {
                Menu {
                    Button("Rename", systemImage: "pencil") { focus?.wrappedValue = id }
                    Button("Remove section", systemImage: "minus.circle", action: remove)
                } label: {
                    Self.dots
                        .foregroundStyle(.pp(.textSecondary))
                        .frame(minWidth: Touch.minimum, minHeight: Touch.minimum)
                        .contentShape(.rect)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                // In this order where it opens upward too.
                .menuOrder(.fixed)
                .fixedSize()
                .accessibilityLabel("More")
                .accessibilityIdentifier("section.more")
            }
    }

    /// The menu's ••• on a line of the name's height.
    private static var dots: some View {
        Text("\(Image(systemName: "ellipsis"))").font(.ppRowTitle)
    }
}

/// Focused with the others `binding` is shared by, where there is one.
private struct Focused: ViewModifier {
    let binding: FocusState<UUID?>.Binding?
    let id: UUID

    func body(content: Content) -> some View {
        if let binding {
            content.focused(binding, equals: id)
        } else {
            content
        }
    }
}

/// An empty section's row, a button that adds to it: the green + on the rail's line, where its
/// first exercise's node will be.
public struct AddExerciseRow: View {
    private let add: () -> Void

    public init(add: @escaping () -> Void) {
        self.add = add
    }

    public var body: some View {
        Button(action: add) {
            RailColumns {
                RailNodeColumn { GreenPlus().font(.ppRowTitle) }
                Text("Add exercise")
                    .font(.ppRowTitle)
                    .foregroundStyle(.pp(.textPrimary))
                    .modifier(RailRowContentFrame())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("section.add")
    }
}

#Preview {
    @Previewable @FocusState var focus: UUID?
    @Previewable @State var name = "Before anyone else is up"
    let ids = [UUID(), UUID()]
    VStack(alignment: .leading, spacing: 0) {
        SectionHead(ids[0], name: name, isEditable: true, focus: $focus) { name = $0 }
        AddExerciseRow { }
        SectionHead(ids[1], name: "", isEditable: true, focus: $focus)
    }
    .padding(Spacing.sm)
    .background(Color.pp(.surface))
    .padding()
    .background(Color.pp(.background))
}
#endif
