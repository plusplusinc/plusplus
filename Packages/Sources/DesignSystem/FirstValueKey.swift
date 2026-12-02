import SwiftUI

/// A preference that keeps the first value a subtree reports, ignoring later ones. A protocol,
/// not one generic key: a preference is known by its type, so one key per value type would mix
/// every preference of that type in a subtree.
nonisolated protocol FirstValueKey: PreferenceKey where Value == Wrapped? {
    associatedtype Wrapped
}

nonisolated extension FirstValueKey {
    static var defaultValue: Value {
        nil
    }

    static func reduce(value: inout Value, nextValue: () -> Value) {
        value = value ?? nextValue()
    }
}
