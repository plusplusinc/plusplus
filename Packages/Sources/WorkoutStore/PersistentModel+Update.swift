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
}
