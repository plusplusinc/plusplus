import DesignSystem
import Health
import Session
import SwiftUI
import WorkoutStore

/// Settings, opened from the drawer's Settings button over the drawer: a sheet as tall as its rows
/// (`FittingSheet`), each a setting's name and what it is set to, one even gap apart. A row opens
/// where it is to what changes it, closing any other, and the sheet grows with it: Reminders
/// (`ReminderChoice`) and Calendar sync (`CalendarChoice`), for every subroutine; where the phone
/// has Apple Health, Apple Health (`HealthChoice`); Appearance (`AppearanceOptions`); and Weight.
/// Then a row that pushes About (`AboutScreen`), at the height the sheet stands at. A choice takes
/// at once, with no Save: the sheet and the app behind it recolor under the finger.
struct SettingsSheet: View {
    let session: AppSession
    @Environment(Look.self) private var look
    @Environment(\.weightUnit) private var weightUnit
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(AppWeightUnit.key) private var chosenUnit: WeightUnit?
    /// The row that is open; one at a time.
    @State private var open: Row?
    /// The phone's own light or dark, once read.
    @State private var phone: ColorScheme?
    /// Whether the phone can open the Health app (`HealthChoice.healthApp`), read with Health's
    /// access.
    @State private var opensHealth = true
    /// The same for Calendar (`CalendarChoice.calendarApp(on:)`).
    @State private var opensCalendar = true
    @State private var isAboutOpen = false

    private enum Row {
        case reminders
        case calendar
        case health
        case appearance
        case weight
    }

    var body: some View {
        FittingSheet(title: "Settings") {
            VStack(spacing: Spacing.sm) {
                ReminderChoice(
                    reminders: session.reminders,
                    isOpen: open == .reminders,
                    onToggle: { toggle(.reminders) },
                )
                CalendarChoice(
                    calendar: session.calendar,
                    opensCalendar: opensCalendar,
                    isOpen: open == .calendar,
                    onToggle: { toggle(.calendar) },
                )
                if let access = session.health.access, access != .unavailable {
                    HealthChoice(
                        access: access,
                        opensHealth: opensHealth,
                        ask: session.askToSaveToHealth,
                        isOpen: open == .health,
                        onToggle: { toggle(.health) },
                    )
                }
                appearance
                weight
                InfoRow("About", destination: .screen { isAboutOpen = true })
                    // As tall as the rows that open.
                    .padding(.vertical, Spacing.xs)
                    .settingsCard()
            }
            // An answer from iOS, or Calendar's, opens and closes room in its row. Here rather than
            // on the row, under which the others jumped to their places.
            .animation(answered, value: session.reminders.status)
            .animation(answered, value: session.calendar.status)
            .animation(answered, value: session.calendar.save)
            .animation(answered, value: session.health.access)
            .navigationDestination(isPresented: $isAboutOpen) { AboutScreen() }
        }
        // Read here, not at launch, so HealthKit stays off the way to the first frame; again
        // back from the system's settings or the Health app, so the row shows what was changed
        // there, and a Health or Calendar app deleted meanwhile takes its button with it.
        .onAppear(perform: readApps)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                readApps()
            }
        }
        // A sheet is a presentation of its own: the window's held scheme reached it as it
        // opened but not as it changed, and a choice of Light left the sheet dark over a light
        // window. Nor does a sheet drop a scheme it was given when given nil, so with Automatic on
        // it is held to the phone's own: given nil, Dark then Automatic on a light phone stayed
        // dark.
        // Before the phone is read, nil, as the sheet opens following it.
        .preferredColorScheme(look.colorScheme ?? phone)
        .phoneScheme($phone)
    }

    private var answered: Animation? {
        reduceMotion ? nil : .tapChange
    }

    private var appearance: some View {
        SettingRow("Appearance", value: look.choice.name, isOpen: open == .appearance) {
            toggle(.appearance)
        } content: {
            AppearanceOptions(
                chosen: look.choice,
                isVoid: Binding { look.isVoid } set: { look.isVoid = $0 },
                offersVoid: look.offersVoid,
            ) { choice in
                withAnimation(reduceMotion ? nil : .tapChange) { look.choose(choice) }
            }
        }
    }

    /// The unit weights read and are entered in, one for the whole app; a piece of equipment can
    /// have its own (`EquipmentEditor`). It reads the phone's region's until someone chooses one,
    /// and every weight already set or logged reads in it at once, stored as it was.
    private var weight: some View {
        SettingRow("Weight", value: weightUnit.name, isOpen: open == .weight) {
            toggle(.weight)
        } content: {
            StackingChoice(
                label: "Weight",
                choices: WeightUnit.allCases.map { ($0, $0.name) },
                selection: Binding { weightUnit } set: { unit in
                    withAnimation(reduceMotion ? nil : .tapChange) { chosenUnit = unit }
                    Task { await session.useWeightUnit(unit) }
                },
            )
            .padding([.horizontal, .bottom], Spacing.sm)
        }
        .sensoryFeedback(.picked, trigger: weightUnit)
    }

    private func toggle(_ row: Row) {
        withAnimation(reduceMotion ? nil : .tapChange) { open = open == row ? nil : row }
    }

    private func readApps() {
        session.health.refresh()
        // Each answers false unless the scheme is declared, in `Config/Info.plist`.
        opensHealth = UIApplication.shared.canOpenURL(HealthChoice.healthApp)
        opensCalendar = CalendarChoice.calendarApp(on: .now)
            .map(UIApplication.shared.canOpenURL) ?? false
    }
}

/// Apple Health's row (`SettingRow`), from the system's permission. It is not
/// a switch: Apple asks apps to leave Health sharing to the system's privacy settings, so
/// nothing here turns syncing off. Never asked, Off, and it opens to a green "Sync to Apple
/// Health", Log's prompt's words, which brings up Apple's sheet; allowed, On, to a neutral "Manage
/// in Apple Health" that opens the Health app, and where to go in it; denied, Off, to a green
/// "Enable in Apple Health" and the same line (`SettingChange`). Where the phone can't open the
/// Health app (`opensHealth`), as with it deleted, the two that would open it show only the line,
/// saying it is in Apple Health. One row whose words change, so an answer from its button changes
/// them in place. Dismissing Log's prompt changes nothing here.
struct HealthChoice: View {
    let access: HealthAccess
    let opensHealth: Bool
    /// The ask, and once allowed, every workout already in Log synced
    /// (`AppSession.askToSaveToHealth()`).
    let ask: () async -> Void
    let isOpen: Bool
    let onToggle: () -> Void

    /// The Health app's front page. Apple documents no link into Health; this one opens it on
    /// iOS 27, and no deeper page can be reached.
    static let healthApp = URL(string: "x-apple-health://")!

    /// Where to go in Health. The stops after "then" are joined by no-break spaces, so the
    /// line breaks after "then" and none ends on a stop's arrow.
    private static let stops = "then Privacy\u{A0}›\u{A0}Apps\u{A0}›\u{A0}PlusPlus"

    @Environment(\.openURL) private var openURL

    var body: some View {
        let isOn = access == .on
        SettingRow(
            "Apple Health",
            value: isOn ? "On" : "Off",
            isOff: !isOn,
            isOpen: isOpen,
            onToggle: onToggle,
        ) {
            SettingChange(change, isOn: isOn)
        }
    }

    private var change: SettingChange.Way {
        if access == .notAsked {
            return .button("Sync to Apple Health") { Task { await ask() } }
        }
        guard opensHealth else {
            return .directions("In Apple Health, tap your picture,\u{A0}\(Self.stops)")
        }
        return .button(
            access == .on ? "Manage in Apple Health" : "Enable in Apple Health",
            symbol: "heart.fill",
            opens: "Apple Health",
            note: "Tap your picture,\u{A0}\(Self.stops)",
        ) { openURL(Self.healthApp) }
    }
}

#Preview {
    SettingsSheet(session: AppSession(
        workout: Workout(name: "Upper body"),
        store: nil,
        namer: .muscleGroupsOnly,
    ))
    .environment(Look(defaults: UserDefaults(suiteName: "preview") ?? .standard))
}
