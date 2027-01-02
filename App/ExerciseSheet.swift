import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// A workout row's values, a `ValueRow` for each part its exercise has, under the exercise's
/// equipment, in a workout its sets once one is logged (`SheetSets`), and its cues and comments,
/// each opening in a page pushed in the sheet (`ExerciseWords`).
/// A row's stepper opens one at a time. Changes apply as they're made, a ruler's drag at the
/// lift and as it comes to rest, not on every tick. The More menu
/// holds Jump to here, in a workout with somewhere to go (`onJump`); Create section, outside one,
/// where a section can start (`onNewSection`); Swap exercise…, while a set
/// is left to do, which pushes the list to pick another from inside the sheet at full height
/// (`SwapScreen`), back coming to the sheet at its old height and a pick closing it;
/// Customize…, which pushes the exercise's Customize form inside the sheet (its back
/// chevron returns to the sheet, the change showing), and Remove. Each opening starts afresh,
/// on the row's values, even one asked for as the last sheet goes down; after Create, the new
/// row's sheet opens with that form already pushed.
struct ExerciseSheet<Customize: View, Sets: View>: View {
    @Binding var item: WorkoutExercise
    let session: AppSession
    /// The names of the equipment the exercise uses, in display order.
    let equipment: [String]
    /// The names of the exercises in a superset with it, which share its round count, or nil.
    let partners: String?
    /// The values it steps, in order (`Workout.sheetParts(of:)`).
    let parts: [SheetPart]
    /// Its superset's rest; nil for a plain row.
    var rounds: RoundSteps?
    /// The person's heart rate zones, which a ride's target may name.
    var heartRateZones: [HeartRateRange] = []
    /// The exercise's Customize form, pushed inside the sheet.
    @ViewBuilder let customize: () -> Customize
    let onDelete: () -> Void
    /// Makes this exercise the current one, the sheet gone; nil where that does nothing: with no
    /// workout running, on the current exercise, or with its sets all logged.
    var onJump: (() -> Void)?
    /// Starts a section at this exercise, the sheet gone; nil where none can start.
    var onNewSection: (() -> Void)?
    /// Makes what Swap exercise… lists, as it's tapped; nil where the row can't be swapped, its
    /// sets all logged.
    var swap: (() -> ExerciseSwap)?
    /// Its sets, some logged, in a workout (`SheetSets`); nothing otherwise.
    @ViewBuilder let sets: () -> Sets
    /// Told as a ruler starts moving, as the finger lifts, and as it comes to rest, once the
    /// value is written, so the lift saves at once.
    let onRulerMotion: (RulerMotion) -> Void
    /// Whether it opens with Customize already pushed, as after Create.
    var opensCustomizing = false
    /// Whether it opens with the swap list already pushed, as from a held row's menu.
    var opensSwapping = false
    /// Whether it opens with the cues' page already pushed, as a tap on the note does.
    var opensOnCues = false

    /// The row, and a superset's rest, as a ruler's drag has them, until it rests: written on
    /// every tick, a value redrew the whole workout screen behind the sheet, and the list the
    /// workout was opened from, and the ruler dropped frames.
    @State var hold = RulerHold<WorkoutExercise>()
    @State var roundRestHold = RulerHold<Int>()
    @State private var isCustomizing = false
    /// What the swap list offers, while it is pushed.
    @State private var swapping: ExerciseSwap?
    @State private var rise = SheetRise()
    /// The height the sheet left for the page pushed at full height.
    @State private var heightBeforePage: PresentationDetent?
    /// `detent` once changed; nil reads as it opened, so the first layout is already final: set
    /// from `onAppear`, the sheet laid out twice in its first frame, an `OnScrollGeometryChange`
    /// fault.
    @State private var changedDetent: PresentationDetent?
    @State private var open: SheetPart?
    /// The height the sheet grew to, to fit a row, and the one it grew from; detents from then
    /// on, so the sheet stays there while it's open. Without the one it grew from, a sheet that
    /// had grown before stood at no detent as it began to grow again, and the system dropped it to
    /// medium for a frame.
    @State private var fitted: Set<PresentationDetent> = []
    /// A row is growing below the large height: the sheet grows to fit once its content has the
    /// row's new height, or not at all once the row has grown, so a later change in height
    /// (a footer's, a value's) never grows it.
    @State private var growing: RowGrowth?
    /// The sheet's height inside its safe area, which a `.height` detent measures.
    @State private var sheetHeight: CGFloat = 0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroller in
                ScrollView {
                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        if !equipment.isEmpty {
                            Tags(equipment)
                                .padding(.bottom, Spacing.xs)
                        }
                        sets()
                        ExerciseWords(
                            of: item.exercise,
                            session: session,
                            page: opensOnCues ? .cues : nil,
                        ) { open = nil }
                        ForEach(parts, id: \.self) { part in
                            row(
                                part,
                                onVary: { vary(part, scroller, $0) },
                                onToggle: { toggle(part, scroller) },
                            )
                            .id(part)
                        }
                    }
                    .padding(.horizontal, Spacing.md)
                    .padding(.vertical, Spacing.md)
                }
                .onScrollGeometryChange(for: CGFloat.self, of: \.endY) { _, overflow in
                    fit(overflow)
                }
                .headerGround()
            }
            .background(Color.pp(.background))
            .navigationTitle(item.exercise.name)
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $isCustomizing) {
                customize()
            }
            .navigationDestination(item: Binding { swapping } set: { if $0 == nil { endSwap() } }) {
                SwapScreen(swap: $0) { dismiss() } onRefused: { endSwap() }
            }
            .toolbar {
                // A long name wraps to a second line, its two lines about the same length,
                // rather than cutting off after a few words. The bar caps its size, as it does
                // the system's title, and a long press shows it large.
                ToolbarItem(placement: .principal) {
                    BalancedText(item.exercise.name, lineLimit: 2)
                        .font(.ppBarTitle)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityShowsLargeContentViewer()
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    moreMenu
                }
            }
        }
        // Search in Customize's Equipment list takes the sheet to full height. Set on the stack,
        // above every pushed screen: set on Customize, it never reached Equipment, which
        // Customize pushes, and the sheet rose only with the keyboard and fell back with it.
        .environment(\.expandSheet, SheetExpansion { detent = .large })
        .environment(\.fillSheet, SheetFill { $0 ? fill() : unfill() })
        .onAppear(perform: pushPageIfOpening)
        .onChange(of: item) { hold.landed() }
        .onChange(of: rounds?.seconds()) { roundRestHold.landed() }
        // Swiped down while a ruler coasts: what it showed last is written.
        .onDisappear {
            if hold.isMoving {
                rulerMoved(.resting)
            }
        }
        // Left mid-drag: what the ruler shows is written and saved, as at a lift, whether
        // `WorkoutLauncher`'s save of what is held runs before this or after: the lift saves too.
        .onReceive(
            NotificationCenter.default
                .publisher(for: UIApplication.willResignActiveNotification),
        ) { _ in
            if hold.isMoving {
                rulerMoved(.coasting)
            }
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { sheetHeight = $0 }
        .rises(by: rise)
        .presentationDetents(detents, selection: Binding { detent } set: { detent = $0 })
        .presentationDragIndicator(.visible)
        .sheetGround()
    }

    /// At the medium height an open ruler sat near the screen's bottom edge, under the thumb's
    /// reach, and the rows under it were cut off. Any row that opens with the sheet below large
    /// grows it by what its content now overflows, in the row's own motion; the system holds a
    /// height past large to large. The content's size is the open row's from the first frame of
    /// its animation, so this lands a layout pass after the tap, not after the row has opened.
    /// In a sheet the scroll view's container already excludes the bar and the home indicator
    /// (measured on iOS 27), so the overflow alone is what the sheet grows by.
    private func fit(_ overflow: CGFloat) {
        guard let growth = growing else { return }
        growing = nil
        guard overflow > 0, detent != .large else { return }
        let grown = PresentationDetent.height(sheetHeight + overflow)
        fitted = [detent, grown]
        withAnimation(motion(of: growth)) {
            detent = grown
        }
    }

    /// In a superset, sets are rounds, shared with its partners.
    private func isRounds(_ part: SheetPart) -> Bool {
        part == .plan(.sets) && partners != nil
    }

    /// A part's row: the plan's through `PlanValueRow`, a superset's rest after each round its
    /// own, stepped through the workout.
    @ViewBuilder
    private func row(
        _ part: SheetPart,
        onVary: @escaping (() -> Void) -> Void,
        onToggle: @escaping () -> Void,
    ) -> some View {
        let auto = isAuto(part)
        switch part {
        case let .plan(plan):
            PlanValueRow(
                item: held,
                part: plan,
                // Rounds read as the bare count under their label, "Rounds, 3", not "3 sets".
                label: isRounds(part) ? "Rounds" : nil,
                note: note(on: part),
                tag: auto == nil ? nil : "Auto",
                showsTag: auto?.wrappedValue == true,
                spokenValue: isRounds(part) ? item.value(of: plan, locale: locale) : nil,
                isOpen: open == part,
                onToggle: onToggle,
                onRulerMotion: rulerMoved,
                bySet: .init(
                    word: WorkoutExercise.progressWord(inRounds: rounds?.repeats == true),
                    onVary: onVary,
                ),
                accessory: auto.map(autoSwitch),
                footer: auto.map { restFooter(isAuto: $0.wrappedValue, of: part) },
            )
        case .heartRate:
            heartRateRow(isOpen: open == part, onToggle: onToggle)
        case .restAfterRound:
            roundRestRow(part, isOpen: open == part, onToggle: onToggle)
        }
    }

    /// Opens or closes a part's stepper. Once one has opened, the sheet scrolls only as far as
    /// it takes to show the whole row, its keys below its edge included, so a row in view stays
    /// put.
    private func toggle(_ part: SheetPart, _ scroller: ScrollViewProxy) {
        guard open != part else {
            growing = nil
            withAnimation(.tapChange) { open = nil }
            return
        }
        grow(.opening, part, scroller) { open = part }
    }

    /// Makes an open part Constant or Variable, whose lines take more room than its keys: the
    /// sheet grows, and scrolls, as for a row that opens.
    private func vary(_ part: SheetPart, _ scroller: ScrollViewProxy, _ change: () -> Void) {
        grow(.varying, part, scroller, change)
    }

    private func grow(
        _ growth: RowGrowth,
        _ part: SheetPart,
        _ scroller: ScrollViewProxy,
        _ change: () -> Void,
    ) {
        growing = detent == .large ? nil : growth
        withAnimation(motion(of: growth)) {
            change()
        } completion: {
            growing = nil
            guard open == part else { return }
            withAnimation(.tapChange) {
                scroller.scrollTo(part)
            }
        }
    }

    /// A row turning Variable is slower than one opening, since more of it moves; with Reduce
    /// Motion its lines take their places at once.
    private func motion(of growth: RowGrowth) -> Animation? {
        switch growth {
        case .opening: .tapChange
        case .varying: reduceMotion ? nil : .roll
        }
    }
}

/// What makes a row of a sheet taller: opening, or its value turning Variable.
private enum RowGrowth {
    case opening
    case varying
}

extension ExerciseSheet {
    /// As changed, else as it opened: at full height on the cues' page, or under the swap list.
    private var detent: PresentationDetent {
        get { changedDetent ?? (opensOnCues || opensSwapping ? .large : .medium) }
        nonmutating set { changedDetent = newValue }
    }

    private var detents: Set<PresentationDetent> {
        fitted.union([.medium, .large])
    }

    private var moreMenu: some View {
        Menu("More", systemImage: "ellipsis") {
            ForEach(moreActions) { action in
                Button(
                    action.title,
                    systemImage: action.systemImage,
                    role: action.isDestructive ? .destructive : nil,
                    action: action.action,
                )
            }
        }
        .accessibilityIdentifier("exerciseSheet.more")
    }

    private var moreActions: [RailMenuItem] {
        RailMenuItem.rowActions(
            jump: onJump.map { jump in
                {
                    dismiss()
                    jump()
                }
            },
            newSection: onNewSection.map { newSection in
                {
                    dismiss()
                    newSection()
                }
            },
            swap: swap.map { swap in
                {
                    // Both before the push (`SheetRise`).
                    rise()
                    fill()
                    swapping = swap()
                }
            },
            customize: { isCustomizing = true },
            remove: {
                dismiss()
                onDelete()
            },
        )
    }

    /// Once for each swap list: again, with no height kept, would take a sheet left large down.
    private func endSwap() {
        guard swapping != nil else { return }
        swapping = nil
        unfill()
    }

    /// To full height for a page about to be pushed.
    private func fill() {
        heightBeforePage = detent
        detent = .large
    }

    /// Back from the page, the sheet at the height it had, unless dragged to another since.
    private func unfill() {
        if detent == .large {
            detent = heightBeforePage ?? .medium
        }
        heightBeforePage = nil
    }

    /// After Create, Customize is pushed before the sheet's first frame, so the sheet rises on
    /// it with no push to see.
    private func pushPageIfOpening() {
        if opensSwapping, let swap {
            withTransaction(\.disablesAnimations, true) {
                // Back from the list, it comes down to where a tap on the row opens it.
                heightBeforePage = .medium
                swapping = swap()
            }
        }
        guard opensCustomizing else { return }
        withTransaction(\.disablesAnimations, true) {
            isCustomizing = true
        }
    }
}
