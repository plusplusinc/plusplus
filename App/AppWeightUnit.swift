import SwiftUI
import WorkoutStore

/// The unit weights read and are entered in across the app, but on equipment with a unit of its
/// own (`EquipmentList.weightUnit(of:)`): the one chosen in Settings (`SettingsSheet`), else, until
/// someone chooses, the phone's region's. Set at the root, so every screen and sheet reads
/// `\.weightUnit`; the session is told too (`AppSession.useWeightUnit(_:)`), which reads what is
/// open and listed in it.
struct AppWeightUnit: ViewModifier {
    /// A launch argument (`-weight-unit kg`) answers it too.
    static let key = "weight-unit"

    @AppStorage(Self.key) private var chosen: WeightUnit?
    @Environment(\.locale) private var locale

    func body(content: Content) -> some View {
        content.environment(\.weightUnit, chosen ?? WeightUnit(region: locale))
    }
}

extension EnvironmentValues {
    /// The app's weight unit, the region's outside the app's root, as in a preview.
    @Entry var weightUnit = WeightUnit(region: .current)
}
