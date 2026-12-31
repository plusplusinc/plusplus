import SwiftData

/// The stored shapes the app opens, oldest first, with a stage between each. V1 to V31 are gone:
/// no phone holds a store that old. A few of their models, which V32 and V33 store unchanged, stay
/// under the version that declared them (`StoreSchemaV23`, `V29`, `V31`).
enum StoreMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [
            StoreSchemaV32.self,
            StoreSchemaV33.self,
        ]
    }

    static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: StoreSchemaV32.self, toVersion: StoreSchemaV33.self),
        ]
    }

    /// The current shape, the plan's last.
    static let current = StoreSchemaV33.self
}
