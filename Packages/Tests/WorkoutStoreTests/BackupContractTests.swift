import Foundation
import Testing
@testable import WorkoutStore

/// The record contract the server is built from: one example payload per kind, written beside
/// the server's code and copied into `Fixtures/BackupV1`. Each decodes as this build's document
/// and encodes back to the same keys and values, so a field renamed on either side fails here.
@Suite("Backup contract")
struct BackupContractTests {
    private static func fixture(_ kind: BackupRecord.Kind) throws -> Data {
        let folder = try #require(Bundle.module.url(forResource: "Fixtures", withExtension: nil))
        return try Data(contentsOf: folder.appending(path: "BackupV1/\(kind.rawValue).json"))
    }

    /// The fixture decoded as `Document` and encoded again, beside the fixture, both as JSON
    /// objects, so key order and spacing don't count.
    private static func roundTrip<Document: Codable>(
        _: Document.Type,
        _ kind: BackupRecord.Kind,
    ) throws -> (written: NSDictionary, fixture: NSDictionary) {
        let data = try fixture(kind)
        let document = try BackupDocument.decoded(Document.self, from: data)
        let written = try JSONSerialization.jsonObject(with: BackupDocument.encoded(document))
        let fixture = try JSONSerialization.jsonObject(with: data)
        return try (#require(written as? NSDictionary), #require(fixture as? NSDictionary))
    }

    @Test("Every kind's example payload reads as its document and writes back the same")
    func everyKindMatches() throws {
        let pairs = try [
            Self.roundTrip(BackupDocument.Workout.self, .workout),
            Self.roundTrip(BackupDocument.WorkoutSession.self, .workoutSession),
            Self.roundTrip(BackupDocument.Exercise.self, .exercise),
            Self.roundTrip(BackupDocument.Customization.self, .customization),
            Self.roundTrip(BackupDocument.Equipment.self, .equipment),
            Self.roundTrip(BackupDocument.WeekPlan.self, .weekPlan),
        ]
        for (kind, pair) in zip(BackupRecord.Kind.allCases, pairs) {
            #expect(pair.written == pair.fixture, "\(kind.rawValue)")
        }
    }
}
