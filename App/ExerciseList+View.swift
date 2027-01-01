import DesignSystem
import SwiftUI
import WorkoutStore

/// Every exercise, built-in and created, A to Z under letter headings, narrowed by search and
/// by filters: the list Add exercise (`ExercisePicker`) and Swap exercise (`SwapScreen`) show.
///
/// Under the bar, the filters' buttons, Muscle, Kind, Level, and Equipment (`FilterBar`),
/// read and write the host's filter through a binding, so it outlives the list. While one is on,
/// the list is one list with no letter headings and no index: the matches, in the order
/// `ExerciseFilter` gives; then Create; then an "Also needs" section for each piece one short of
/// the chosen equipment, headed by a button that adds it (`NeedsHeader`).
/// The first row has no line over it, where it would rule off the buttons. Each change puts
/// the list back at its top and tells VoiceOver the count. All but Kind choose in a sheet
/// (`ExerciseFilterSheet`), applied with each tap.
///
/// Down the trailing edge, the system's section index lists the letters that have an exercise
/// (`lettered()`), in green; a tap on one jumps to its heading, and a drag along it scrubs
/// through them. VoiceOver reads it as one adjustable "Section index". It hides while
/// searching and while the keyboard is up, when the matches are few and the keyboard covers
/// most of it, while a filter's sheet is up, and goes with the headings under a filter.
///
/// Search is a round button at the bar's top trailing edge, which opens out to the left into a
/// field across the bar (`BarSearchField`), which the bar's leading button, Close, turns into.
/// The field covers the bar's title too.
///
/// A typed word that names a filter's choice, "back" or "dumbbells", offers it on a line under
/// the filters' buttons (`FilterOffer`, `FilterOfferLine`): a tap turns the choice on, takes
/// the word out of the search, and leaves the keyboard up, the field keeping its caret; VoiceOver
/// hears the new count.
///
/// Search does not take focus when the list opens. The list is the fast path: with the
/// keyboard down, the whole list is in reach of a thumb and a pick is one tap.
///
/// Create follows the typing (`ExerciseList.offersCreate(for:)`): with something typed and no
/// exercise of exactly that name, Create “…” is the list's last row, green as what makes
/// something is; with no matches it is the only row, so the list narrows down to it and there
/// is no separate no-results view. Under a filter it is the matches' last row even with
/// nothing typed, "Create exercise", with a line of what it carries (`createRow(isFirst:)`).
/// A tap makes the exercise at once (`ExerciseList.createdName(from:)`) and hands it to the
/// host.
struct ExerciseListView<BarLeading: View, RowActions: ViewModifier>: View {
    let exercises: ExerciseList
    /// What Swap exercise adds; nil in Add exercise.
    let swapping: Swapping?
    /// What a tap on a row does.
    let onTap: (Exercise) -> Void
    /// What else a row does, on its row: Add exercise's hold menu.
    let rowActions: (Exercise) -> RowActions
    /// The host's inline title, drawn by the bar's search so its field covers the title as it
    /// opens.
    let barTitle: LocalizedStringKey
    /// The host's leading bar button, drawn by the bar's search in its own item so its field
    /// takes the button's place as it opens; the host puts none in its toolbar.
    let barLeading: BarLeading
    /// The bar's room for the system's back button on a pushed list (`BarSearch.leadingRoom`).
    let leadingRoom: CGFloat
    /// Runs as search opens, or a filter's button that opens a sheet is tapped, in the tap's own
    /// transaction, so what it changes moves with the field or the filter: Add exercise's sheet
    /// goes to full height.
    var onExpand: () -> Void = { }
    /// Stores the exercise and shows it; the flag says whether it still needs its name, made
    /// with nothing typed.
    let onCreate: (CreatedExercise, _ needsName: Bool) async -> Void

    /// What the list is narrowed by, the host's: in Add exercise, the open workout's kept filter
    /// (`AppSession.addExerciseFilter`), so it is on again at the next opening until cleared.
    @Binding var filter: ExerciseFilter
    /// The filter whose sheet is up.
    @State private var choosing: FilterSheet?
    @State private var query = ""
    @State private var searchPhase = BarSearchPhase.closed
    @State private var top = ListTop()
    /// While a Create's store lands: a second tap meanwhile would make a second exercise.
    @State private var isCreating = false
    @State private var isKeyboardUp = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        exercises: ExerciseList,
        swapping: Swapping? = nil,
        filter: Binding<ExerciseFilter>,
        onTap: @escaping (Exercise) -> Void,
        rowActions: @escaping (Exercise) -> RowActions,
        barTitle: LocalizedStringKey,
        barLeading: BarLeading,
        leadingRoom: CGFloat = 0,
        onExpand: @escaping () -> Void = { },
        onCreate: @escaping (CreatedExercise, _ needsName: Bool) async -> Void,
    ) {
        self.exercises = exercises
        self.swapping = swapping
        _filter = filter
        self.onTap = onTap
        self.rowActions = rowActions
        self.barTitle = barTitle
        self.barLeading = barLeading
        self.leadingRoom = leadingRoom
        self.onExpand = onExpand
        self.onCreate = onCreate
    }

    var body: some View {
        let shown = swapping?.shown(matching: query) ?? .all
        // The list's identity is its filter and resets (`list(_:)`); in a container of its own, so
        // a new one replaces the list alone. Straight on the list, the bar was replaced with it,
        // and its buttons popped where they should slide.
        ZStack {
            if let swapping, shown == .progression {
                ProgressionList(
                    exercises: exercises.progression(with: swapping.current, by: filter),
                    swapping: swapping,
                    equipment: exercises.equipment,
                    onTap: onTap,
                )
                .id(filter)
            } else {
                list(exercises.filtered(by: filter, matching: query, openedFor: openedFor))
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        // Behind the whole screen, not the list's frame: the list gives the keyboard its room
        // and takes it back more slowly than the keyboard leaves, and the window's black
        // showed in between.
        .containerBackground(Color.pp(.background), for: .navigation)
        .onScrollGeometryChange(for: Bool.self) {
            // Past a pixel's rounding.
            $0.contentOffset.y + $0.contentInsets.top > 1
        } action: { top.isScrolled = $1 }
        .headerGround()
        .safeAreaBar(edge: .top) {
            VStack(spacing: 0) {
                if let swapping, swapping.hasProgression {
                    SwapViewChoice(selection: viewChoice(of: swapping), picked: swapping.view)
                }
                filterBar(isOverProgression: shown == .progression)
            }
        }
        .sheet(item: $choosing) { sheet in
            ExerciseFilterSheet(
                sheet: sheet,
                filter: announcedFilter,
                current: swapping.flatMap { exercises.level(of: $0.current) },
                equipment: exercises.equipment,
                onDone: { choosing = nil },
            )
        }
        .modifier(BarSearch(
            text: search,
            title: barTitle,
            leading: barLeading,
            onOpen: onExpand,
            leadingRoom: leadingRoom,
            phaseByHost: $searchPhase,
        ))
    }

    private func filterBar(isOverProgression: Bool) -> some View {
        FilterBar(
            filter: announcedFilter,
            isOverProgression: isOverProgression,
            equipment: exercises.equipment,
            onOpen: open,
            query: query,
            onTake: take,
        )
        // Typed or cleared, the search's text comes with no animation of its own.
        .animation(.filterChange(reduceMotion: reduceMotion), value: filterInForce)
    }

    /// The filter as it narrows the list, and so as its buttons draw it: a swap's search looks
    /// past the filters its list opened with.
    private var filterInForce: ExerciseFilter {
        filter.inForce(openedFor: openedFor, matching: query)
    }

    /// The exercise being swapped, while the filters are those its list opened with.
    private var openedFor: Exercise.ID? {
        swapping.flatMap { $0.isFilterAsOpened ? $0.current.id : nil }
    }

    /// The control of a swap's views, whose tap closes a search: the view tapped is what shows,
    /// all of it, with Level off.
    private func viewChoice(of swapping: Swapping) -> Binding<SwapView> {
        let shown = swapping.shown(matching: query)
        return Binding { shown } set: { picked in
            guard picked != shown else {
                // All exercises, showing for a search, is then where the search is left to.
                swapping.view = picked
                return
            }
            withAnimation(.filterChange(reduceMotion: reduceMotion)) {
                swapping.view = picked
                filter = filter.moved(from: shown, to: picked)
                query = ""
                searchPhase = .closed
            }
        }
    }

    /// The search's text, each change to it also showing the list from its top, on the first
    /// match, since a list keeps its scroll as its rows change (`showingTop(of:)`, for a `List`).
    /// At the write, not from a change of the text, which can be skipped. A list at its top
    /// stays there and keeps its rows: a new one at every key doubled a key's work. A swap's
    /// search that takes the list to its other view, or back, turns Level off with it.
    private var search: Binding<String> {
        Binding { query } set: { changed in
            guard changed != query else { return }
            if let swapping {
                filter = filter.moved(
                    from: swapping.shown(matching: query),
                    to: swapping.shown(matching: changed),
                )
            }
            query = changed
            top.reset()
        }
    }

    /// A tap on a filter that opens a sheet, all but Kind, takes Add exercise to full height, as
    /// search does (decided 2026-11-22), so the sheet sits over the list, which shows above it
    /// narrowing with each tap.
    private func open(_ sheet: FilterSheet) {
        UIApplication.shared.dropKeyboard()
        onExpand()
        choosing = sheet
    }

    /// Takes an offer: its choice on, its words out of the search, which stays open with the
    /// keyboard up. The text changes first, so the count VoiceOver hears is the list's. The choice
    /// joins the filters lit as it was tapped, not ones a swap's search was looking past.
    private func take(_ offer: FilterOffer) {
        // Read before the text goes, which brings back the filters a swap's search looks past: a
        // choice among those would then be no change, and not kept.
        let lit = filterInForce
        var changed = lit
        changed.turnOn(offer.choice)
        // One transaction for both: the offer line leaving with its words and the filter's
        // change. The text alone, outside it, took the line away at once and the buttons moved
        // frames later.
        withAnimation(.filterChange(reduceMotion: reduceMotion)) {
            query = offer.remainingText
            change(from: lit, to: changed)
        }
    }

    private var announcedFilter: Binding<ExerciseFilter> {
        Binding { filterInForce } set: { change(from: filterInForce, to: $0) }
    }

    /// Writes the filter, `lit` the one in force until then, and tells VoiceOver how many
    /// exercises show after each change, all through this one place: it cannot glance at the list
    /// behind a filter's sheet. At the write, not from a change of the filter, which can be
    /// skipped. Every change, Clear, an offer, a chip, is one `.tapChange` transaction, so the
    /// filter buttons move alike on and off. Level alone changed leaves the rest as they are, a
    /// swap's search looking past them too
    /// (`ExerciseFilter.keeping(_:from:)`).
    private func change(from lit: ExerciseFilter, to changed: ExerciseFilter) {
        let (kept, isLevelAlone) = filter.keeping(changed, from: lit)
        let opened = isLevelAlone ? openedFor : nil
        let shown = if let swapping, swapping.shown(matching: query) == .progression {
            exercises.progression(with: swapping.current, by: kept)
        } else {
            exercises.filtered(by: kept, matching: query, openedFor: opened).matches
        }
        withAnimation(.filterChange(reduceMotion: reduceMotion)) {
            filter = kept
            if !isLevelAlone { swapping?.filterChosen() }
        }
        AccessibilityNotification.Announcement(FilterBar.countText(shown.count)).post()
    }

    private func list(_ filtered: FilteredExercises) -> some View {
        List {
            if filter.isOn {
                ForEach(filtered.matches) { exercise in
                    row(exercise)
                        .listRowSeparator(
                            exercise.id == filtered.matches.first?.id ? .hidden : .automatic,
                            edges: .top,
                        )
                }
                if ExerciseList.createdName(from: query).isEmpty || exercises
                    .offersCreate(for: query)
                {
                    createRow(isFirst: filtered.matches.isEmpty)
                }
                ForEach(filtered.alsoNeeds) { section in
                    Section {
                        ForEach(section.items, content: row)
                    } header: {
                        NeedsHeader(
                            needed: exercises.equipment.needed(section.piece) ?? "",
                            addTitle: exercises.equipment.name(of: section.piece) ?? "",
                        ) {
                            announcedFilter.wrappedValue.equipment.insert(.piece(section.piece))
                        }
                        .modifier(PinnedHeading())
                    }
                }
            } else {
                // With no filter on, the matches are the search's alone.
                ForEach(filtered.matches.lettered()) { section in
                    Section {
                        ForEach(section.exercises, content: row)
                    } header: {
                        Text(section.letter)
                            .font(.ppRowDetail)
                            .fontWeight(.semibold)
                            .foregroundStyle(.pp(.textSecondary))
                            .modifier(PinnedHeading())
                    }
                    .indexLabel(section.letter, isShown: showsIndex)
                }
                if exercises.offersCreate(for: query) {
                    createRow(isFirst: filtered.matches.isEmpty)
                }
            }
        }
        // A new filter is a new list, from its top: the results are new. So is a search changed
        // with the list scrolled (`search`). The two are the list's identity, not a scroll asked
        // from a change: a `List` takes none from a scroll position, and one through its proxy is
        // lost as the index goes in the same update.
        .id([filter, top.resets] as [AnyHashable])
        .readsKeyboard(isUp: $isKeyboardUp)
        // The index takes the tint: green, as in the design, rather than the system's blue,
        // which in this app marks something arriving.
        .tint(.pp(.accentThin))
    }

    /// Not under a filter's sheet either: the sheet floats clear of the screen's edges, and the
    /// index's letters showed down its side.
    private var showsIndex: Bool {
        query.isEmpty && !isKeyboardUp && choosing == nil
    }

    private func row(_ exercise: Exercise) -> some View {
        ExerciseListRow(
            exercise: exercise,
            equipment: exercises.equipment,
            check: swapping?.check(on: exercise.id) ?? .none,
            onTap: { onTap(exercise) },
        )
        .modifier(rowActions(exercise))
    }

    /// Create: with something typed, Create "…" makes an exercise of that name; with nothing
    /// typed, under a filter, "Create exercise" makes one named
    /// `ExerciseList.unnamedExerciseName`, whose Customize opens with the name to type over.
    /// Either way it starts with the lit filters' groups, equipment, and kind
    /// (`ExerciseList.creation`); the row's detail line shows the groups and equipment.
    private func createRow(isFirst: Bool) -> some View {
        let typed = ExerciseList.createdName(from: query)
        let needsName = typed.isEmpty
        return Button {
            guard !isCreating else { return }
            UIApplication.shared.dropKeyboard()
            isCreating = true
            let created = exercises.creation(from: query, by: filter, openedFor: openedFor)
            Task {
                await onCreate(created, needsName)
                isCreating = false
            }
        } label: {
            CreateLabel(
                title: needsName ? "Create exercise" : "Create \u{201C}\(typed)\u{201D}",
                detail: filterInForce.carriedLine(exercises.equipment),
            )
            // A list draws the separator from the row's first text, past the +; this one
            // starts at the row's edge, where a result row's does.
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        }
        .listRowBackground(Color.pp(.background))
        // No line under it, which would close a list that goes on to "Also needs"; and none
        // over it as the list's first row, where it ruled off the filters' buttons with unequal
        // room on its two sides. After a match, the line between the two stays: a line between
        // two rows goes when either hides its side of it.
        .listRowSeparator(.hidden, edges: isFirst ? .all : .bottom)
        .accessibilityIdentifier("picker.create")
    }
}

#Preview {
    @Previewable @State var filter = ExerciseFilter()
    NavigationStack {
        ExerciseListView(
            exercises: .builtIn,
            filter: $filter,
            onTap: { _ in },
            rowActions: { _ in EmptyModifier() },
            barTitle: "Add exercise",
            barLeading: EmptyView(),
            onCreate: { _, _ in },
        )
        .navigationTitle("Add exercise")
        .navigationBarTitleDisplayMode(.inline)
    }
}
