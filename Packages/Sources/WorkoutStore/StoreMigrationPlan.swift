import SwiftData

/// The stored shapes the app opens, oldest first, with a stage between each. V1 to V31 are gone:
/// no phone holds a store that old. A few of their models, which later ones store unchanged, stay
/// under the version that declared them (`StoreSchemaV23`, `V29`, `V31`).
enum StoreMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [
            StoreSchemaV32.self,
            StoreSchemaV33.self,
            StoreSchemaV34.self,
            StoreSchemaV35.self,
            StoreSchemaV36.self,
            StoreSchemaV37.self,
        ]
    }

    static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: StoreSchemaV32.self, toVersion: StoreSchemaV33.self),
            .lightweight(fromVersion: StoreSchemaV33.self, toVersion: StoreSchemaV34.self),
            .lightweight(fromVersion: StoreSchemaV34.self, toVersion: StoreSchemaV35.self),
            .lightweight(fromVersion: StoreSchemaV35.self, toVersion: StoreSchemaV36.self),
            .lightweight(fromVersion: StoreSchemaV36.self, toVersion: StoreSchemaV37.self),
        ]
    }

    /// The current shape, the plan's last.
    static let current = StoreSchemaV37.self
}
