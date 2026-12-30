import SwiftData

/// Every stored shape the app has shipped, oldest first, and a lightweight stage between each,
/// but for the two that move rows to a renamed model (`moveSessions`, `moveWorkouts`):
/// SwiftData can't rename a model, and a rename by inference drops its rows with no error.
enum StoreMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [
            RoutineSchemaV1.self,
            RoutineSchemaV2.self,
            RoutineSchemaV3.self,
            RoutineSchemaV4.self,
            RoutineSchemaV5.self,
            RoutineSchemaV6.self,
            RoutineSchemaV7.self,
            RoutineSchemaV8.self,
            RoutineSchemaV9.self,
            RoutineSchemaV10.self,
            RoutineSchemaV11.self,
            RoutineSchemaV12.self,
            RoutineSchemaV13.self,
            RoutineSchemaV14.self,
            StoreSchemaV15.self,
            StoreSchemaV16.self,
            StoreSchemaV17.self,
            StoreSchemaV18.self,
            StoreSchemaV19.self,
            StoreSchemaV20.self,
            StoreSchemaV21.self,
            StoreSchemaV22.self,
            StoreSchemaV23.self,
            StoreSchemaV24.self,
            StoreSchemaV25.self,
            StoreSchemaV26.self,
            StoreSchemaV27.self,
            StoreSchemaV28.self,
            StoreSchemaV29.self,
            StoreSchemaV30.self,
            StoreSchemaV31.self,
            StoreSchemaV32.self,
            StoreSchemaV33.self,
        ]
    }

    static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: RoutineSchemaV1.self, toVersion: RoutineSchemaV2.self),
            .lightweight(fromVersion: RoutineSchemaV2.self, toVersion: RoutineSchemaV3.self),
            .lightweight(fromVersion: RoutineSchemaV3.self, toVersion: RoutineSchemaV4.self),
            .lightweight(fromVersion: RoutineSchemaV4.self, toVersion: RoutineSchemaV5.self),
            .lightweight(fromVersion: RoutineSchemaV5.self, toVersion: RoutineSchemaV6.self),
            .lightweight(fromVersion: RoutineSchemaV6.self, toVersion: RoutineSchemaV7.self),
            .lightweight(fromVersion: RoutineSchemaV7.self, toVersion: RoutineSchemaV8.self),
            .lightweight(fromVersion: RoutineSchemaV8.self, toVersion: RoutineSchemaV9.self),
            .lightweight(fromVersion: RoutineSchemaV9.self, toVersion: RoutineSchemaV10.self),
            .lightweight(fromVersion: RoutineSchemaV10.self, toVersion: RoutineSchemaV11.self),
            .lightweight(fromVersion: RoutineSchemaV11.self, toVersion: RoutineSchemaV12.self),
            .lightweight(fromVersion: RoutineSchemaV12.self, toVersion: RoutineSchemaV13.self),
            .lightweight(fromVersion: RoutineSchemaV13.self, toVersion: RoutineSchemaV14.self),
            .lightweight(fromVersion: RoutineSchemaV14.self, toVersion: StoreSchemaV15.self),
            .custom(
                fromVersion: StoreSchemaV15.self,
                toVersion: StoreSchemaV16.self,
                willMigrate: moveSessions(in:),
                didMigrate: nil,
            ),
            .custom(
                fromVersion: StoreSchemaV16.self,
                toVersion: StoreSchemaV17.self,
                willMigrate: moveWorkouts(in:),
                didMigrate: nil,
            ),
            .lightweight(fromVersion: StoreSchemaV17.self, toVersion: StoreSchemaV18.self),
            .lightweight(fromVersion: StoreSchemaV18.self, toVersion: StoreSchemaV19.self),
            .lightweight(fromVersion: StoreSchemaV19.self, toVersion: StoreSchemaV20.self),
            .lightweight(fromVersion: StoreSchemaV20.self, toVersion: StoreSchemaV21.self),
            .lightweight(fromVersion: StoreSchemaV21.self, toVersion: StoreSchemaV22.self),
            .lightweight(fromVersion: StoreSchemaV22.self, toVersion: StoreSchemaV23.self),
            .lightweight(fromVersion: StoreSchemaV23.self, toVersion: StoreSchemaV24.self),
            .lightweight(fromVersion: StoreSchemaV24.self, toVersion: StoreSchemaV25.self),
            .lightweight(fromVersion: StoreSchemaV25.self, toVersion: StoreSchemaV26.self),
            .lightweight(fromVersion: StoreSchemaV26.self, toVersion: StoreSchemaV27.self),
            .lightweight(fromVersion: StoreSchemaV27.self, toVersion: StoreSchemaV28.self),
            .lightweight(fromVersion: StoreSchemaV28.self, toVersion: StoreSchemaV29.self),
            .lightweight(fromVersion: StoreSchemaV29.self, toVersion: StoreSchemaV30.self),
            .lightweight(fromVersion: StoreSchemaV30.self, toVersion: StoreSchemaV31.self),
            .lightweight(fromVersion: StoreSchemaV31.self, toVersion: StoreSchemaV32.self),
            .lightweight(fromVersion: StoreSchemaV32.self, toVersion: StoreSchemaV33.self),
        ]
    }

    /// The current shape, the plan's last.
    static let current = StoreSchemaV33.self
}
