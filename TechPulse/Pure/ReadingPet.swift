import Foundation

/// Miso, the reading cat in Progress: quizzes earn coins, coins buy meals,
/// meals grow the cat (docs/superpowers/specs/2026-12-09-reading-pet-design.md).
///
/// Coins are not stored. They are counted from the reader's quiz history —
/// the `quizPassed` Learning Events the app already keeps — less what meals
/// have cost, so there is no balance to drift from the record behind it.
enum ReadingPet {
    struct Pass {
        let concept: String
        let date: Date
    }

    enum Stage: Equatable { case kitten, young, cat, big }

    /// Never worse than asleep: a cat left alone gets sleepy, not sick, so
    /// coming back is a welcome, not a guilt trip.
    enum Mood: Equatable { case happy, hungry, asleep }

    static let mealCost = 3

    /// One coin per Concept per day. Retaking the same quiz on the same day
    /// pays once, so coins follow learning rather than repetition.
    static func coinsEarned(_ passes: [Pass], calendar: Calendar) -> Int {
        Set(passes.map { "\($0.concept)\u{1F}\(calendar.startOfDay(for: $0.date).timeIntervalSince1970)" }).count
    }

    static func coins(_ passes: [Pass], meals: Int, calendar: Calendar) -> Int {
        max(0, coinsEarned(passes, calendar: calendar) - meals * mealCost)
    }

    static func stage(meals: Int) -> Stage {
        switch meals {
        case ..<10: .kitten
        case ..<30: .young
        case ..<60: .cat
        default: .big
        }
    }

    /// By calendar days since the last meal: today is happy, one or two days
    /// hungry, three or more asleep. Never fed is hungry — a new kitten asking
    /// for its first meal, not one that has been left.
    static func mood(lastFed: Date?, now: Date, calendar: Calendar) -> Mood {
        guard let lastFed else { return .hungry }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: lastFed),
                                           to: calendar.startOfDay(for: now)).day ?? 0
        switch days {
        case ..<1: return .happy
        case 1...2: return .hungry
        default: return .asleep
        }
    }
}
