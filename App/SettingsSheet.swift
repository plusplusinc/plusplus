import DesignSystem
import Health
import Session
import SwiftUI
import WorkoutStore

/// How the app looks, a sheet at full height only, opened from the drawer's Settings button over
/// the drawer, with an inline title and the system's Close leading and the drag indicator, as the
/// exercise sheet has. Groups under labels in the headings' style, each starting where its
/// card's content does: Appearance (`AppearanceChoice`): Light and Dark, Automatic, and Void;
/// then Units (`UnitsChoice`); then, where the phone has Apple Health, Apple Health
/// (`HealthChoice`); then, in a build that can send any, Usage data (`UsageChoice`); then, with no
/// label, a row that pushes About (`AboutScreen`). A choice takes at once, with no Save: the sheet
/// and the app behind it recolor under the finger.
struct SettingsSheet: View {
    let health: HealthSaving
    let askToSaveToHealth: () async -> Void
    let usage: UsageSharing
    let shareUsage: () async -> Void
    /// Reads every weight in the unit chosen (`AppSession.useWeightUnit(_:)`).
    let useWeightUnit: (WeightUnit) async -> Void
    @Environment(Look.self) private var look
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    /// The phone's own light or dark, once read.
    @State private var phone: ColorScheme?
    /// Whether the phone can open the Health app (`HealthChoice.healthApp`), read with Health's
    /// access.
    @State private var opensHealth = true
    @State private var isAboutOpen = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    GroupLabel("Appearance")
                    AppearanceChoice(look: look, phone: phone)
                    GroupLabel("Units")
                        .padding(.top, Spacing.lg)
                    UnitsChoice(use: useWeightUnit)
                    if let access = health.access, access != .unavailable {
                        GroupLabel("Apple Health")
                            .padding(.top, Spacing.lg)
                        HealthChoice(
                            access: access,
                            opensHealth: opensHealth,
                            ask: askToSaveToHealth,
                        )
                    }
                    if usage.isAvailable {
                        GroupLabel("Usage data")
                            .padding(.top, Spacing.lg)
                        UsageChoice(usage: usage, share: shareUsage)
                    }
                    InfoRow("About", destination: .screen { isAboutOpen = true })
                        .settingsCard()
                        .padding(.top, Spacing.lg)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Spacing.md)
                .padding(.top, Spacing.md)
                .padding(.bottom, Spacing.xl)
            }
            .background { Color.pp(.background).ignoresSafeArea() }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $isAboutOpen) { AboutScreen() }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
        // Read here, not at launch, so HealthKit stays off the way to the first frame; again
        // back from the system's settings or the Health app, so the card shows what was changed
        // there, and a Health app deleted meanwhile takes its button with it.
        .onAppear(perform: readHealth)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                readHealth()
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
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .sheetGround()
    }

    private func readHealth() {
        health.refresh()
        // Answers false unless the scheme is declared, in `Config/Info.plist`.
        opensHealth = UIApplication.shared.canOpenURL(HealthChoice.healthApp)
    }
}

/// Appearance as iOS's Display & Brightness lays out its own: one card, the two looks' pictures
/// side by side (`AppearancePicture`), then the system's switches, Automatic and Void, split by
/// the separator. With Automatic on, the chosen picture is the look in effect now, and tapping
/// one holds it and turns Automatic off; turned off, the look in effect stays. Void draws the
/// dark picture in its colors. Void's row shows only where it can do something
/// (`Look.offersVoid`): with Light held it goes, the card's height closing on `.snappy` as the
/// row fades in place, nothing else moving; with Reduce Motion, a crossfade.
struct AppearanceChoice: View {
    let look: Look
    /// The phone's own light or dark, once read.
    let phone: ColorScheme?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shown = look.shown(phone: phone)
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(Appearance.allCases, id: \.self) { appearance in
                    AppearancePicture(
                        appearance,
                        isChosen: shown == appearance,
                        isVoid: look.isVoid,
                    ) {
                        look.choose(appearance)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, Spacing.md)
            .sensoryFeedback(.picked, trigger: shown)
            CardSeparator()
            SwitchRow(
                "Automatic",
                hint: "Follows your phone's light or dark",
                isOn: Binding { look.isAutomatic } set: { look.setAutomatic($0, phone: phone) },
            )
            if look.offersVoid {
                VStack(spacing: 0) {
                    CardSeparator()
                    SwitchRow(
                        "Void",
                        hint: "True black whenever the app is dark",
                        isOn: Binding { look.isVoid } set: { look.isVoid = $0 },
                    )
                }
                .transition(.opacity)
            }
        }
        .settingsCard()
        .animation(reduceMotion ? .fade : .snappy, value: look.offersVoid)
    }
}

/// The unit weights read and are entered in, one for the whole app; a piece of equipment can have
/// its own (`EquipmentEditor`). It reads the phone's region's until someone chooses one, and every
/// weight already set or logged reads in it at once, stored as it was.
struct UnitsChoice: View {
    let use: (WeightUnit) async -> Void

    @AppStorage(AppWeightUnit.key) private var chosen: WeightUnit?
    @Environment(\.weightUnit) private var weightUnit

    var body: some View {
        ChoiceRow(
            "Weight",
            value: Binding { weightUnit } set: { unit in
                chosen = unit
                Task { await use(unit) }
            },
            of: WeightUnit.allCases,
            name: \.name,
        )
        .settingsCard()
    }
}

/// Apple Health's card, "Sync workouts" (`SettingRow`), from the system's permission. It is not
/// a switch: Apple asks apps to leave Health sharing to the system's privacy settings, so
/// nothing here turns syncing off. Never asked, Off, and a green "Sync to Apple Health", Log's
/// prompt's words, brings up Apple's sheet; allowed, On, with a neutral "Manage in Apple Health"
/// that opens the Health app, and where to go in it; denied, Off, with a green "Enable in Apple
/// Health" and the same line. Where the phone can't open the Health app (`opensHealth`), as with
/// it deleted, the two that would open it show only the line, saying it is in Apple Health. One
/// card whose words change, so an answer from its button changes them in place. Dismissing Log's
/// prompt changes nothing here.
struct HealthChoice: View {
    let access: HealthAccess
    let opensHealth: Bool
    /// The ask, and once allowed, every workout already in Log synced
    /// (`AppSession.askToSaveToHealth()`).
    let ask: () async -> Void

    /// The Health app's front page. Apple documents no link into Health; this one opens it on
    /// iOS 27, and no deeper page can be reached.
    static let healthApp = URL(string: "x-apple-health://")!

    /// Where to go in Health. The stops after "then" are joined by no-break spaces, so the
    /// line breaks after "then" and none ends on a stop's arrow.
    private static let stops = "then Privacy\u{A0}›\u{A0}Apps\u{A0}›\u{A0}PlusPlus"

    @Environment(\.openURL) private var openURL

    var body: some View {
        let isOn = access == .on
        SettingRow("Sync workouts", value: isOn ? "On" : "Off", isOn: isOn, change: change)
    }

    private var change: SettingRow.Change {
        if access == .notAsked {
            return .button("Sync to Apple Health") { Task { await ask() } }
        }
        guard opensHealth else {
            return .directions("In Apple Health, tap your picture,\u{A0}\(Self.stops)")
        }
        return .button(
            access == .on ? "Manage in Apple Health" : "Enable in Apple Health",
            opens: "Apple Health",
            note: "Tap your picture,\u{A0}\(Self.stops)",
        ) { openURL(Self.healthApp) }
    }
}

/// A switch on a Settings card: its name at a row title's size, the system's switch
/// trailing; at accessibility sizes, the switch under the name. What it does is its hint.
struct SwitchRow: View {
    let title: LocalizedStringKey
    let hint: LocalizedStringKey
    @Binding var isOn: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(_ title: LocalizedStringKey, hint: LocalizedStringKey, isOn: Binding<Bool>) {
        self.title = title
        self.hint = hint
        _isOn = isOn
    }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                // The switch under the name, which takes the card's whole width: beside it, at
                // AX5 on a 375-point phone, "Automatic" broke mid-word.
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    name
                        .accessibilityHidden(true)
                    Toggle(isOn: $isOn) { name }
                        .labelsHidden()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Toggle(isOn: $isOn) { name }
            }
        }
        .accessibilityHint(hint)
        .padding(.vertical, Spacing.sm + Spacing.xs)
    }

    private var name: some View {
        Text(title)
            .font(.ppRowTitle)
            .foregroundStyle(.pp(.textPrimary))
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A group's label on Settings: the headings' style, as "Also needs" is (`NeedsHeader`), a step
/// above its control.
private struct GroupLabel: View {
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.ppRowDetail)
            .fontWeight(.semibold)
            .foregroundStyle(.pp(.textSecondary))
            .accessibilityAddTraits(.isHeader)
            // In by a card's own inset (`settingsCard()`), so it starts where the card's
            // content does.
            .padding(.leading, Spacing.md)
            .padding(.bottom, Spacing.sm)
    }
}

/// A Settings group's divider, as the exercise sheet's are (`ValueRow`): two pixels thick.
struct CardSeparator: View {
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Rectangle()
            .fill(.pp(.separator))
            .frame(height: 2 / displayScale)
    }
}

#Preview {
    SettingsSheet(
        health: HealthSaving(client: .unavailable),
        askToSaveToHealth: { },
        usage: UsageSharing(client: nil),
        shareUsage: { },
        useWeightUnit: { _ in },
    )
    .environment(Look(defaults: UserDefaults(suiteName: "preview") ?? .standard))
}

#Preview("375 points") {
    ScrollView {
        AppearanceChoice(
            look: Look(defaults: UserDefaults(suiteName: "preview") ?? .standard),
            phone: .dark,
        )
        .padding(.horizontal, Spacing.md)
    }
    .frame(width: 375)
    .background(Color.pp(.background))
}
