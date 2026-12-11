import Testing
import Foundation
@testable import TechPulse

/// What crosses into the widget's App Group: these eight fields and nothing
/// else, to the group both entitlements name.
@Suite("Widget snapshot")
struct WidgetSnapshotTests {

    @Test("a snapshot encodes exactly its eight fields")
    func encodesEightKeys() throws {
        // Every optional filled, so an omitted nil cannot hide a key.
        let snapshot = WidgetSnapshot(streakDays: 2, readToday: 1, dailyGoal: 3,
                                      nextDotName: "RAG", nextDotCluster: "LLM Engineering",
                                      conceptsLit: 4, conceptsTotal: 90, generatedAt: .now)
        let data = try JSONEncoder().encode(snapshot)
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])

        #expect(Set(object.keys) == [
            "streakDays", "readToday", "dailyGoal", "nextDotName", "nextDotCluster",
            "conceptsLit", "conceptsTotal", "generatedAt",
        ])
    }

    @Test("the snapshot is written to the agreed App Group")
    func appGroup() {
        #expect(WidgetSnapshot.appGroup == "group.com.johnchen.TechPulse")
    }
}
