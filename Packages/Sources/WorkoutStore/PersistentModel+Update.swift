import SwiftData

extension PersistentModel {
    /// Sets `field` to `value` only if it differs, so a model whose values are unchanged stays
    /// clean and saves nothing. Returns whether it set it.
    @discardableResult
    func update<Value: Equatable>(
        _ field: ReferenceWritableKeyPath<Self, Value>,
        to value: Value,
    ) -> Bool {
        guard self[keyPath: field] != value else { return false }
        self[keyPath: field] = value
        return true
    }

    // A value a later version stored, which this one can't read, stays as stored until it is
    // changed here: a save writes a value only where the stored one reads as another.

    /// Sets `field` to `value`'s raw value, unless the one stored reads as `value` already, one
    /// this version doesn't know reading as `fallback`.
    func update<Value: RawRepresentable<String> & Equatable>(
        _ field: ReferenceWritableKeyPath<Self, String>,
        to value: Value,
        unreadAs fallback: Value,
    ) {
        if (Value(rawValue: self[keyPath: field]) ?? fallback) != value {
            self[keyPath: field] = value.rawValue
        }
    }

    /// Sets `field` as `update(_:to:unreadAs:)` does, one this version doesn't know reading as
    /// none.
    func update<Value: RawRepresentable<String> & Equatable>(
        _ field: ReferenceWritableKeyPath<Self, String?>,
        to value: Value?,
    ) {
        if self[keyPath: field].flatMap(Value.init(rawValue:)) != value {
            self[keyPath: field] = value?.rawValue
        }
    }
}
