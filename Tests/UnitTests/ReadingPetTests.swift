import Testing
import Foundation
@testable import TechPulse

@Suite("Reading pet")
struct ReadingPetTests {

    private let calendar = Calendar(identifier: .gregorian)
    private let now = Date(timeIntervalSince1970: 1_800_000_000)   // a fixed afternoon

    private func day(_ offset: Int, hour: Int = 10) -> Date {
        let start = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .hour, value: offset * 24 + hour, to: start)!
    }

    // MARK: Coins

    @Test("each concept passed pays one coin a day, however often it is retaken")
    func oneCoinPerConceptPerDay() {
        let passes: [ReadingPet.Pass] = [
            .init(concept: "RAG", date: day(0, hour: 9)),
            .init(concept: "RAG", date: day(0, hour: 11)),     // same day: no second coin
            .init(concept: "RAG", date: day(-1)),               // another day: a coin
            .init(concept: "Embeddings", date: day(0)),
        ]
        #expect(ReadingPet.coinsEarned(passes, calendar: calendar) == 3)
    }

    @Test("meals spend coins three at a time, and the balance never goes below zero")
    func mealsSpendCoins() {
        let passes = (0..<7).map { ReadingPet.Pass(concept: "C\($0)", date: day(0)) }
        #expect(ReadingPet.coins(passes, meals: 0, calendar: calendar) == 7)
        #expect(ReadingPet.coins(passes, meals: 2, calendar: calendar) == 1)
        #expect(ReadingPet.coins(passes, meals: 5, calendar: calendar) == 0)
        #expect(ReadingPet.mealCost == 3)
    }

    // MARK: Growth

    @Test("the cat grows at 10, 30 and 60 meals",
          arguments: [(0, ReadingPet.Stage.kitten), (9, .kitten), (10, .young), (29, .young),
                      (30, .cat), (59, .cat), (60, .big), (500, .big)])
    func growth(meals: Int, stage: ReadingPet.Stage) {
        #expect(ReadingPet.stage(meals: meals) == stage)
    }

    // MARK: Mood

    @Test("fed today is happy, one or two days is hungry, three or more is asleep")
    func moodByDaysSinceFed() {
        #expect(ReadingPet.mood(lastFed: day(0, hour: 1), now: now, calendar: calendar) == .happy)
        #expect(ReadingPet.mood(lastFed: day(-1, hour: 23), now: now, calendar: calendar) == .hungry)
        #expect(ReadingPet.mood(lastFed: day(-2), now: now, calendar: calendar) == .hungry)
        #expect(ReadingPet.mood(lastFed: day(-3), now: now, calendar: calendar) == .asleep)
        #expect(ReadingPet.mood(lastFed: day(-40), now: now, calendar: calendar) == .asleep)
    }

    @Test("a cat that has never been fed is hungry, not asleep — it is asking for its first meal")
    func newCatIsHungry() {
        #expect(ReadingPet.mood(lastFed: nil, now: now, calendar: calendar) == .hungry)
    }
}
